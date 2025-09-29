const express = require('express');
const cors = require('cors');
const axios = require('axios');
require('dotenv').config();

const app = express();
const PORT = process.env.PORT || 5000;

// Middleware with proper CORS configuration
app.use(cors({
  origin: ['http://localhost:3000', 'http://127.0.0.1:3000'],
  credentials: true,
  methods: ['GET', 'POST', 'PUT', 'DELETE', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization']
}));
app.use(express.json());

// Handle OPTIONS requests
app.options('*', cors());

// Rate limiting
const rateLimit = require('express-rate-limit');
const limiter = rateLimit({
  windowMs: 1 * 60 * 1000, // 1 minute
  max: 30 // limit each IP to 30 requests per minute
});
app.use('/api/', limiter);

// California court IDs - Comprehensive list
const CALIFORNIA_COURTS = [
  // California Supreme Court
  'cal',              // California Supreme Court
  
  // California Courts of Appeal
  'calctapp',         // California Court of Appeal (general/all districts)
  'calctapp1d',       // First District (San Francisco)
  'calctapp2d',       // Second District (Los Angeles/Ventura)  
  'calctapp3d',       // Third District (Sacramento)
  'calctapp4d',       // Fourth District (San Diego/Riverside/Santa Ana)
  'calctapp4ddiv1',   // Fourth District, Division One
  'calctapp4ddiv2',   // Fourth District, Division Two
  'calctapp4ddiv3',   // Fourth District, Division Three
  'calctapp5d',       // Fifth District (Fresno)
  'calctapp6d',       // Sixth District (San Jose)
  
  // California Appellate Divisions
  'calappdeptsuper',  // California Appellate Division of the Superior Court
  
  // Additional California courts that might have published opinions
  'calag',            // California Attorney General Opinions
  
  // Historical California courts (for older cases)
  'calctapp1div1',    // Historical division references
  'calctapp2div1',    
  'calctapp2div2',
  'calctapp2div3',
  'calctapp2div4',
  'calctapp2div5',
  'calctapp2div6',
  'calctapp2div7',
  'calctapp2div8'
];

// API endpoints
app.get('/api/search', async (req, res) => {
  try {
    const { 
      q = '', 
      page = 1, 
      order_by = '',
      date_filed_after,
      date_filed_before,
      case_name,
      docket_number,
      citation,
      judge,
      highlight = 'on',
      debug = false
    } = req.query;

    // Build court filter for California
    const courtFilter = CALIFORNIA_COURTS.map(court => `court_id:${court}`).join(' OR ');
    const statusFilter = 'status:Published';
    
    // Combine query with California court filter
    let fullQuery = q;
    if (fullQuery) {
      fullQuery = `(${fullQuery}) AND (${courtFilter}) AND ${statusFilter}`;
    } else {
      fullQuery = `(${courtFilter}) AND ${statusFilter}`;
    }

    // Build API request parameters
    const params = {
      q: fullQuery,
      type: 'o', // Opinion clusters
      highlight
    };

    if (order_by && order_by !== 'score') {
    params.order_by = order_by;
    }

    // Add optional filters
    if (date_filed_after) params.filed_after = date_filed_after;
    if (date_filed_before) params.filed_before = date_filed_before;
    if (case_name) params.caseName = case_name;
    if (docket_number) params.docketNumber = docket_number;
    if (citation) params.citation = citation;
    if (judge) params.judge = judge;

    // Add pagination
    if (page > 1) {
      params.page = page;
    }

    console.log('API Request params:', params);
    console.log(`Searching ${CALIFORNIA_COURTS.length} California courts`);

    const response = await axios.get(
      'https://www.courtlistener.com/api/rest/v4/search/',
      {
        params,
        headers: {
          'Authorization': `Token ${process.env.COURTLISTENER_API_KEY}`
        }
      }
    );

    // If debug mode, add court info to response
    if (debug === 'true') {
      response.data.debug = {
        courts_searched: CALIFORNIA_COURTS,
        court_count: CALIFORNIA_COURTS.length,
        query: fullQuery
      };
    }

    res.json(response.data);
  } catch (error) {
    console.error('Search error:', error.response?.data || error.message);
    res.status(error.response?.status || 500).json({
      error: error.response?.data?.detail || error.message || 'Search failed'
    });
  }
});

// Get list of California courts being searched
app.get('/api/courts', (req, res) => {
  res.json({
    courts: CALIFORNIA_COURTS,
    count: CALIFORNIA_COURTS.length,
    descriptions: {
      'cal': 'California Supreme Court',
      'calctapp': 'California Court of Appeal (all districts)',
      'calctapp1d': 'First District (San Francisco)',
      'calctapp2d': 'Second District (Los Angeles/Ventura)',
      'calctapp3d': 'Third District (Sacramento)',
      'calctapp4d': 'Fourth District (San Diego/Riverside/Santa Ana)',
      'calctapp4ddiv1': 'Fourth District, Division One',
      'calctapp4ddiv2': 'Fourth District, Division Two', 
      'calctapp4ddiv3': 'Fourth District, Division Three',
      'calctapp5d': 'Fifth District (Fresno)',
      'calctapp6d': 'Sixth District (San Jose)',
      'calappdeptsuper': 'California Appellate Division of the Superior Court',
      'calag': 'California Attorney General Opinions'
    }
  });
});

// Get case details
app.get('/api/case/:clusterId', async (req, res) => {
  try {
    const { clusterId } = req.params;
    
    const response = await axios.get(
      `https://www.courtlistener.com/api/rest/v4/clusters/${clusterId}/`,
      {
        headers: {
          'Authorization': `Token ${process.env.COURTLISTENER_API_KEY}`
        }
      }
    );

    res.json(response.data);
  } catch (error) {
    console.error('Case fetch error:', error.response?.data || error.message);
    res.status(error.response?.status || 500).json({
      error: error.response?.data?.detail || error.message || 'Failed to fetch case details'
    });
  }
});

// Health check
app.get('/api/health', (req, res) => {
  res.json({ status: 'ok', apiKeyConfigured: !!process.env.COURTLISTENER_API_KEY });
});

app.listen(PORT, () => {
  console.log(`[BACKEND] Server running on http://localhost:${PORT}`);
  console.log(`[BACKEND] API Key configured: ${process.env.COURTLISTENER_API_KEY ? 'Yes' : 'No'}`);
  console.log(`[BACKEND] Searching ${CALIFORNIA_COURTS.length} California courts`);
});
