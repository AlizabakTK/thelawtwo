#!/bin/bash

# California Legal Research App - Setup Script
# Clean version without special characters

set -e  # Exit on error

echo "================================================"
echo "California Legal Research App - Setup Wizard"
echo "================================================"
echo ""

# Check for Node.js
if ! command -v node &> /dev/null; then
    echo "[ERROR] Node.js is not installed. Please install Node.js (v16+) first."
    echo "Visit: https://nodejs.org/"
    exit 1
fi

# Check for npm
if ! command -v npm &> /dev/null; then
    echo "[ERROR] npm is not installed. Please install npm first."
    exit 1
fi

echo "[OK] Node.js and npm detected"
echo ""

# Prompt for API key
echo "Please enter your Court Listener API key:"
echo "(Get one at: https://www.courtlistener.com/api/)"
echo ""
echo "NOTE: The key will be visible as you type/paste it."
echo "This is normal and helps with paste issues."
echo ""
echo -n "API Key: "
read API_KEY
echo ""

if [ -z "$API_KEY" ]; then
    echo "[ERROR] API key cannot be empty"
    echo ""
    echo "Alternative: You can manually create the .env file later:"
    echo "  1. Navigate to: california-legal-research/backend/"
    echo "  2. Create a file named .env"
    echo "  3. Add this line: COURTLISTENER_API_KEY=your_key_here"
    echo ""
    echo "Do you want to continue without an API key? (y/n)"
    read -r response
    if [[ "$response" =~ ^[Yy]$ ]]; then
        API_KEY="PLACEHOLDER_ADD_YOUR_KEY"
        echo "[WARNING] Using placeholder - remember to update backend/.env file!"
    else
        echo "Exiting setup..."
        exit 1
    fi
else
    echo "[OK] API key received (length: ${#API_KEY} characters)"
fi
echo ""

# Create project directory
PROJECT_DIR="california-legal-research"
if [ -d "$PROJECT_DIR" ]; then
    echo "[WARNING] Directory '$PROJECT_DIR' already exists."
    echo "Do you want to remove it and start fresh? (y/n)"
    read -r response
    if [[ "$response" =~ ^[Yy]$ ]]; then
        rm -rf "$PROJECT_DIR"
    else
        echo "Exiting setup..."
        exit 1
    fi
fi

mkdir -p "$PROJECT_DIR"
cd "$PROJECT_DIR"

echo "[INFO] Creating project structure..."

# Create backend directory and files
mkdir -p backend
cd backend

# Create package.json for backend
cat > package.json << 'EOF'
{
  "name": "california-legal-research-backend",
  "version": "1.0.0",
  "description": "Backend for California Legal Research App",
  "main": "server.js",
  "scripts": {
    "start": "node server.js",
    "dev": "nodemon server.js"
  },
  "dependencies": {
    "express": "^4.18.2",
    "cors": "^2.8.5",
    "axios": "^1.6.0",
    "dotenv": "^16.3.1",
    "express-rate-limit": "^7.1.0"
  },
  "devDependencies": {
    "nodemon": "^3.0.1"
  }
}
EOF

# Create .env file
cat > .env << EOF
COURTLISTENER_API_KEY=$API_KEY
PORT=5000
EOF

# Create server.js with all fixes included
cat > server.js << 'EOF'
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
      order_by = 'score',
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
      order_by,
      highlight
    };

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
EOF

# Install backend dependencies
echo "[INFO] Installing backend dependencies..."
npm install

cd ..

# Create frontend
echo "[INFO] Creating React frontend..."
npx create-react-app frontend --template typescript
cd frontend

# Install additional frontend dependencies
echo "[INFO] Installing additional frontend dependencies..."
npm install axios date-fns lucide-react

# Create frontend components and files
mkdir -p src/components
mkdir -p src/services
mkdir -p src/types

# Create types with debug field included
cat > src/types/index.ts << 'EOF'
export interface Opinion {
  id: number;
  author_id: number | null;
  cites: any[];
  download_url: string | null;
  local_path: string | null;
  per_curiam: boolean;
  sha1: string;
  snippet: string;
  type: string;
  meta: {
    timestamp: string;
    date_created: string;
  };
}

export interface SearchResult {
  absolute_url: string;
  attorney: string;
  caseName: string;
  caseNameFull: string;
  citation: string[];
  citeCount: number;
  cluster_id: number;
  court: string;
  court_citation_string: string;
  court_id: string;
  dateArgued: string | null;
  dateFiled: string;
  dateReargued: string | null;
  dateReargumentDenied: string | null;
  docketNumber: string;
  docket_id: number;
  judge: string;
  lexisCite: string;
  meta: {
    timestamp: string;
    date_created: string;
    score: {
      bm25: number;
    };
  };
  neutralCite: string;
  opinions: Opinion[];
  status: string;
  syllabus: string;
}

export interface SearchResponse {
  count: number;
  next: string | null;
  previous: string | null;
  results: SearchResult[];
  debug?: {
    courts_searched: string[];
    court_count: number;
    query: string;
  };
}
EOF

# Create API service with getCourts function
cat > src/services/api.ts << 'EOF'
import axios from 'axios';
import { SearchResponse } from '../types';

const API_BASE = 'http://localhost:5000/api';

const api = axios.create({
  baseURL: API_BASE,
});

export const searchCases = async (params: {
  q?: string;
  page?: number;
  order_by?: string;
  date_filed_after?: string;
  date_filed_before?: string;
  case_name?: string;
  docket_number?: string;
  citation?: string;
  judge?: string;
  debug?: boolean;
}): Promise<SearchResponse> => {
  const response = await api.get('/search', { params });
  return response.data;
};

export const getCaseDetails = async (clusterId: number) => {
  const response = await api.get(`/case/${clusterId}`);
  return response.data;
};

export const checkHealth = async () => {
  const response = await api.get('/health');
  return response.data;
};

export const getCourts = async () => {
  const response = await api.get('/courts');
  return response.data;
};
EOF

# Create SearchForm component
cat > src/components/SearchForm.tsx << 'EOF'
import React, { useState } from 'react';
import { Search, Filter, Calendar, User, FileText, Hash } from 'lucide-react';

interface SearchFormProps {
  onSearch: (params: any) => void;
  loading: boolean;
}

export const SearchForm: React.FC<SearchFormProps> = ({ onSearch, loading }) => {
  const [query, setQuery] = useState('');
  const [showAdvanced, setShowAdvanced] = useState(false);
  const [advancedParams, setAdvancedParams] = useState({
    case_name: '',
    docket_number: '',
    citation: '',
    judge: '',
    date_filed_after: '',
    date_filed_before: '',
    order_by: 'score'
  });

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    onSearch({
      q: query,
      ...advancedParams
    });
  };

  return (
    <form onSubmit={handleSubmit} className="search-form">
      <div className="search-main">
        <div className="search-input-wrapper">
          <Search size={20} />
          <input
            type="text"
            placeholder="Search California case law..."
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            className="search-input"
          />
          <button type="submit" disabled={loading} className="search-button">
            {loading ? 'Searching...' : 'Search'}
          </button>
        </div>
        <button
          type="button"
          onClick={() => setShowAdvanced(!showAdvanced)}
          className="advanced-toggle"
        >
          <Filter size={16} />
          Advanced Search
        </button>
      </div>

      {showAdvanced && (
        <div className="advanced-filters">
          <div className="filter-row">
            <div className="filter-group">
              <label><FileText size={16} /> Case Name</label>
              <input
                type="text"
                value={advancedParams.case_name}
                onChange={(e) => setAdvancedParams({...advancedParams, case_name: e.target.value})}
                placeholder="e.g., Smith v. Jones"
              />
            </div>
            <div className="filter-group">
              <label><Hash size={16} /> Docket Number</label>
              <input
                type="text"
                value={advancedParams.docket_number}
                onChange={(e) => setAdvancedParams({...advancedParams, docket_number: e.target.value})}
                placeholder="e.g., A123456"
              />
            </div>
          </div>

          <div className="filter-row">
            <div className="filter-group">
              <label><FileText size={16} /> Citation</label>
              <input
                type="text"
                value={advancedParams.citation}
                onChange={(e) => setAdvancedParams({...advancedParams, citation: e.target.value})}
                placeholder="e.g., 123 Cal.App.4th 456"
              />
            </div>
            <div className="filter-group">
              <label><User size={16} /> Judge</label>
              <input
                type="text"
                value={advancedParams.judge}
                onChange={(e) => setAdvancedParams({...advancedParams, judge: e.target.value})}
                placeholder="Judge name"
              />
            </div>
          </div>

          <div className="filter-row">
            <div className="filter-group">
              <label><Calendar size={16} /> Date Filed After</label>
              <input
                type="date"
                value={advancedParams.date_filed_after}
                onChange={(e) => setAdvancedParams({...advancedParams, date_filed_after: e.target.value})}
              />
            </div>
            <div className="filter-group">
              <label><Calendar size={16} /> Date Filed Before</label>
              <input
                type="date"
                value={advancedParams.date_filed_before}
                onChange={(e) => setAdvancedParams({...advancedParams, date_filed_before: e.target.value})}
              />
            </div>
          </div>

          <div className="filter-row">
            <div className="filter-group">
              <label>Sort By</label>
              <select
                value={advancedParams.order_by}
                onChange={(e) => setAdvancedParams({...advancedParams, order_by: e.target.value})}
              >
                <option value="score">Relevance</option>
                <option value="dateFiled desc">Date Filed (Newest)</option>
                <option value="dateFiled asc">Date Filed (Oldest)</option>
                <option value="citeCount desc">Most Cited</option>
                <option value="caseName asc">Case Name (A-Z)</option>
              </select>
            </div>
          </div>
        </div>
      )}
    </form>
  );
};
EOF

# Create ResultsList component
cat > src/components/ResultsList.tsx << 'EOF'
import React from 'react';
import { SearchResult } from '../types';
import { Calendar, Gavel, FileText, ExternalLink, Scale } from 'lucide-react';
import { format } from 'date-fns';

interface ResultsListProps {
  results: SearchResult[];
  totalCount: number;
}

export const ResultsList: React.FC<ResultsListProps> = ({ results, totalCount }) => {
  const formatDate = (dateString: string | null) => {
    if (!dateString) return 'N/A';
    try {
      return format(new Date(dateString), 'MMM dd, yyyy');
    } catch {
      return dateString;
    }
  };

  const getCourtBadgeColor = (courtId: string) => {
    if (courtId === 'cal') return 'court-supreme';
    if (courtId.includes('calctapp')) return 'court-appeal';
    return 'court-other';
  };

  if (results.length === 0) {
    return (
      <div className="no-results">
        <Scale size={48} />
        <h3>No results found</h3>
        <p>Try adjusting your search terms or filters</p>
      </div>
    );
  }

  return (
    <div className="results-container">
      <div className="results-header">
        <h2>Found {totalCount.toLocaleString()} California cases</h2>
        <p>Showing {results.length} results</p>
      </div>

      <div className="results-list">
        {results.map((result) => (
          <div key={result.cluster_id} className="result-card">
            <div className="result-header">
              <h3 className="case-name">{result.caseNameFull || result.caseName}</h3>
              <a
                href={`https://www.courtlistener.com${result.absolute_url}`}
                target="_blank"
                rel="noopener noreferrer"
                className="external-link"
              >
                <ExternalLink size={16} />
              </a>
            </div>

            <div className="result-metadata">
              <span className={`court-badge ${getCourtBadgeColor(result.court_id)}`}>
                <Gavel size={14} />
                {result.court}
              </span>
              <span className="date">
                <Calendar size={14} />
                {formatDate(result.dateFiled)}
              </span>
              {result.docketNumber && (
                <span className="docket">
                  <FileText size={14} />
                  {result.docketNumber}
                </span>
              )}
            </div>

            {result.citation && result.citation.length > 0 && (
              <div className="citations">
                <strong>Citations:</strong> {result.citation.join(', ')}
              </div>
            )}

            {result.judge && (
              <div className="judge">
                <strong>Judge:</strong> {result.judge}
              </div>
            )}

            {result.opinions && result.opinions.length > 0 && result.opinions[0].snippet && (
              <div 
                className="snippet"
                dangerouslySetInnerHTML={{ __html: result.opinions[0].snippet }}
              />
            )}

            <div className="result-footer">
              <span className="relevance">
                Relevance: {(result.meta.score.bm25).toFixed(2)}
              </span>
              {result.citeCount > 0 && (
                <span className="cite-count">
                  Cited by {result.citeCount} case{result.citeCount !== 1 ? 's' : ''}
                </span>
              )}
            </div>
          </div>
        ))}
      </div>
    </div>
  );
};
EOF

# Create main App component with all features
cat > src/App.tsx << 'EOF'
import React, { useState, useEffect } from 'react';
import './App.css';
import { SearchForm } from './components/SearchForm';
import { ResultsList } from './components/ResultsList';
import { searchCases, checkHealth, getCourts } from './services/api';
import { SearchResult } from './types';
import { Scale, AlertCircle, CheckCircle, Info } from 'lucide-react';

function App() {
  const [results, setResults] = useState<SearchResult[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [totalCount, setTotalCount] = useState(0);
  const [apiStatus, setApiStatus] = useState<'checking' | 'connected' | 'error'>('checking');
  const [courts, setCourts] = useState<any>(null);
  const [showCourts, setShowCourts] = useState(false);
  const [debugMode, setDebugMode] = useState(false);

  useEffect(() => {
    checkHealth()
      .then(data => {
        setApiStatus(data.apiKeyConfigured ? 'connected' : 'error');
      })
      .catch(() => {
        setApiStatus('error');
      });
    
    getCourts()
      .then(data => {
        setCourts(data);
      })
      .catch(err => {
        console.error('Failed to fetch courts:', err);
      });
  }, []);

  const handleSearch = async (params: any) => {
    setLoading(true);
    setError(null);
    
    try {
      const searchParams = { ...params };
      if (debugMode) {
        searchParams.debug = true;
      }
      const data = await searchCases(searchParams);
      setResults(data.results);
      setTotalCount(data.count);
      
      if (data.debug) {
        console.log('Debug Info:', data.debug);
      }
    } catch (err: any) {
      setError(err.response?.data?.error || err.message || 'Search failed');
      setResults([]);
      setTotalCount(0);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="App">
      <header className="app-header">
        <div className="header-content">
          <div className="logo">
            <Scale size={32} />
            <h1>California Legal Research</h1>
          </div>
          <div className="header-controls">
            <button
              className="courts-toggle"
              onClick={() => setShowCourts(!showCourts)}
              title="View California courts being searched"
            >
              <Info size={16} />
              {courts ? `${courts.count} Courts` : 'Courts'}
            </button>
            <label className="debug-toggle">
              <input
                type="checkbox"
                checked={debugMode}
                onChange={(e) => setDebugMode(e.target.checked)}
              />
              Debug
            </label>
            <div className="api-status">
              {apiStatus === 'checking' && (
                <span className="status-checking">Connecting...</span>
              )}
              {apiStatus === 'connected' && (
                <span className="status-connected">
                  <CheckCircle size={16} /> API Connected
                </span>
              )}
              {apiStatus === 'error' && (
                <span className="status-error">
                  <AlertCircle size={16} /> API Error
                </span>
              )}
            </div>
          </div>
        </div>
        {showCourts && courts && (
          <div className="courts-panel">
            <h3>California Courts Being Searched ({courts.count})</h3>
            <div className="courts-grid">
              {Object.entries(courts.descriptions).map(([id, desc]) => (
                <div key={id} className="court-item">
                  <code>{id}</code>
                  <span>{desc as string}</span>
                </div>
              ))}
            </div>
            <p className="courts-note">
              All published opinions from these California courts are included in search results.
            </p>
          </div>
        )}
      </header>

      <main className="app-main">
        <div className="container">
          <SearchForm onSearch={handleSearch} loading={loading} />
          
          {error && (
            <div className="error-message">
              <AlertCircle size={20} />
              <span>{error}</span>
            </div>
          )}

          {loading ? (
            <div className="loading">
              <div className="spinner"></div>
              <p>Searching California case law...</p>
            </div>
          ) : (
            <ResultsList results={results} totalCount={totalCount} />
          )}
        </div>
      </main>

      <footer className="app-footer">
        <p>Powered by CourtListener API - California Courts Only - {courts && `${courts.count} Courts Indexed`}</p>
      </footer>
    </div>
  );
}

export default App;
EOF

# Create CSS styles
cat > src/App.css << 'EOF'
* {
  margin: 0;
  padding: 0;
  box-sizing: border-box;
}

body {
  font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen',
    'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue',
    sans-serif;
  -webkit-font-smoothing: antialiased;
  -moz-osx-font-smoothing: grayscale;
  background: #f5f5f5;
}

.App {
  min-height: 100vh;
  display: flex;
  flex-direction: column;
}

/* Header */
.app-header {
  background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
  color: white;
  padding: 1.5rem 0;
  box-shadow: 0 2px 8px rgba(0,0,0,0.1);
}

.header-content {
  max-width: 1200px;
  margin: 0 auto;
  padding: 0 2rem;
  display: flex;
  justify-content: space-between;
  align-items: center;
}

.logo {
  display: flex;
  align-items: center;
  gap: 1rem;
}

.logo h1 {
  font-size: 1.75rem;
  font-weight: 600;
}

.header-controls {
  display: flex;
  align-items: center;
  gap: 1.5rem;
}

.courts-toggle {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  background: rgba(255,255,255,0.2);
  border: 1px solid rgba(255,255,255,0.3);
  color: white;
  padding: 0.5rem 1rem;
  border-radius: 6px;
  cursor: pointer;
  transition: background 0.2s;
}

.courts-toggle:hover {
  background: rgba(255,255,255,0.3);
}

.debug-toggle {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-size: 0.875rem;
  cursor: pointer;
}

.debug-toggle input {
  cursor: pointer;
}

.api-status {
  font-size: 0.875rem;
}

.status-checking { color: #ffd700; }
.status-connected { color: #90EE90; display: flex; align-items: center; gap: 0.25rem; }
.status-error { color: #ff6b6b; display: flex; align-items: center; gap: 0.25rem; }

/* Courts Panel */
.courts-panel {
  background: rgba(0,0,0,0.2);
  padding: 1.5rem 2rem;
  margin-top: 1rem;
  border-top: 1px solid rgba(255,255,255,0.2);
  animation: slideDown 0.3s ease;
}

.courts-panel h3 {
  margin-bottom: 1rem;
  font-size: 1.1rem;
}

.courts-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(300px, 1fr));
  gap: 0.75rem;
  margin-bottom: 1rem;
}

.court-item {
  display: flex;
  gap: 1rem;
  padding: 0.5rem;
  background: rgba(255,255,255,0.1);
  border-radius: 4px;
  font-size: 0.875rem;
}

.court-item code {
  font-weight: 600;
  color: #ffd700;
  min-width: 120px;
}

.courts-note {
  font-size: 0.875rem;
  opacity: 0.9;
  font-style: italic;
}

/* Main */
.app-main {
  flex: 1;
  padding: 2rem 0;
}

.container {
  max-width: 1200px;
  margin: 0 auto;
  padding: 0 2rem;
}

/* Search Form */
.search-form {
  background: white;
  border-radius: 12px;
  padding: 1.5rem;
  box-shadow: 0 4px 6px rgba(0,0,0,0.1);
  margin-bottom: 2rem;
}

.search-main {
  display: flex;
  gap: 1rem;
  margin-bottom: 1rem;
}

.search-input-wrapper {
  flex: 1;
  display: flex;
  align-items: center;
  background: #f8f9fa;
  border-radius: 8px;
  padding: 0 1rem;
  border: 2px solid transparent;
  transition: border-color 0.2s;
}

.search-input-wrapper:focus-within {
  border-color: #667eea;
}

.search-input {
  flex: 1;
  border: none;
  background: transparent;
  padding: 0.75rem;
  font-size: 1rem;
  outline: none;
}

.search-button {
  background: #667eea;
  color: white;
  border: none;
  padding: 0.75rem 2rem;
  border-radius: 8px;
  font-size: 1rem;
  font-weight: 500;
  cursor: pointer;
  transition: background 0.2s;
}

.search-button:hover:not(:disabled) {
  background: #5a67d8;
}

.search-button:disabled {
  opacity: 0.6;
  cursor: not-allowed;
}

.advanced-toggle {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  background: transparent;
  border: 2px solid #e2e8f0;
  padding: 0.75rem 1.5rem;
  border-radius: 8px;
  cursor: pointer;
  transition: all 0.2s;
}

.advanced-toggle:hover {
  background: #f8f9fa;
  border-color: #cbd5e0;
}

/* Advanced Filters */
.advanced-filters {
  padding-top: 1rem;
  border-top: 1px solid #e2e8f0;
  animation: slideDown 0.3s ease;
}

@keyframes slideDown {
  from {
    opacity: 0;
    transform: translateY(-10px);
  }
  to {
    opacity: 1;
    transform: translateY(0);
  }
}

.filter-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 1rem;
  margin-bottom: 1rem;
}

.filter-group {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
}

.filter-group label {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-size: 0.875rem;
  font-weight: 500;
  color: #4a5568;
}

.filter-group input,
.filter-group select {
  padding: 0.5rem;
  border: 1px solid #e2e8f0;
  border-radius: 6px;
  font-size: 0.875rem;
}

/* Results */
.results-container {
  animation: fadeIn 0.5s ease;
}

@keyframes fadeIn {
  from { opacity: 0; }
  to { opacity: 1; }
}

.results-header {
  margin-bottom: 1.5rem;
}

.results-header h2 {
  font-size: 1.5rem;
  color: #2d3748;
  margin-bottom: 0.25rem;
}

.results-header p {
  color: #718096;
  font-size: 0.875rem;
}

.results-list {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

/* Result Card */
.result-card {
  background: white;
  border-radius: 8px;
  padding: 1.5rem;
  box-shadow: 0 2px 4px rgba(0,0,0,0.05);
  border: 1px solid #e2e8f0;
  transition: all 0.2s;
}

.result-card:hover {
  box-shadow: 0 4px 12px rgba(0,0,0,0.1);
  transform: translateY(-2px);
}

.result-header {
  display: flex;
  justify-content: space-between;
  align-items: start;
  margin-bottom: 1rem;
}

.case-name {
  font-size: 1.25rem;
  color: #2d3748;
  font-weight: 600;
  flex: 1;
}

.external-link {
  color: #667eea;
  padding: 0.5rem;
  border-radius: 6px;
  transition: background 0.2s;
}

.external-link:hover {
  background: #f7fafc;
}

.result-metadata {
  display: flex;
  gap: 1rem;
  margin-bottom: 1rem;
  flex-wrap: wrap;
}

.result-metadata span {
  display: flex;
  align-items: center;
  gap: 0.25rem;
  font-size: 0.875rem;
}

.court-badge {
  padding: 0.25rem 0.75rem;
  border-radius: 20px;
  font-weight: 500;
}

.court-supreme {
  background: #fef3c7;
  color: #92400e;
}

.court-appeal {
  background: #dbeafe;
  color: #1e3a8a;
}

.court-other {
  background: #e2e8f0;
  color: #475569;
}

.date {
  color: #718096;
}

.docket {
  color: #718096;
}

.citations, .judge {
  margin-bottom: 0.75rem;
  font-size: 0.875rem;
  color: #4a5568;
}

.snippet {
  margin: 1rem 0;
  padding: 1rem;
  background: #f8fafc;
  border-left: 3px solid #667eea;
  font-size: 0.875rem;
  line-height: 1.6;
  color: #4a5568;
}

.snippet mark {
  background: #fef3c7;
  padding: 0.125rem 0.25rem;
  border-radius: 3px;
}

.result-footer {
  display: flex;
  justify-content: space-between;
  padding-top: 1rem;
  border-top: 1px solid #e2e8f0;
  font-size: 0.875rem;
  color: #718096;
}

.relevance {
  font-weight: 500;
  color: #667eea;
}

.cite-count {
  color: #48bb78;
}

/* Loading */
.loading {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 1rem;
  padding: 4rem 0;
}

.spinner {
  width: 48px;
  height: 48px;
  border: 4px solid #e2e8f0;
  border-top-color: #667eea;
  border-radius: 50%;
  animation: spin 1s linear infinite;
}

@keyframes spin {
  to { transform: rotate(360deg); }
}

/* Error */
.error-message {
  background: #fed7d7;
  color: #9b2c2c;
  padding: 1rem 1.5rem;
  border-radius: 8px;
  display: flex;
  align-items: center;
  gap: 0.75rem;
  margin-bottom: 2rem;
}

/* No Results */
.no-results {
  text-align: center;
  padding: 4rem 0;
  color: #718096;
}

.no-results h3 {
  margin: 1rem 0 0.5rem;
  color: #4a5568;
}

/* Footer */
.app-footer {
  background: #2d3748;
  color: #a0aec0;
  padding: 1.5rem 0;
  text-align: center;
  font-size: 0.875rem;
}

/* Responsive */
@media (max-width: 768px) {
  .filter-row {
    grid-template-columns: 1fr;
  }
  
  .search-main {
    flex-direction: column;
  }
  
  .result-metadata {
    flex-direction: column;
    gap: 0.5rem;
  }
  
  .container {
    padding: 0 1rem;
  }
  
  .header-controls {
    flex-direction: column;
    gap: 0.5rem;
  }
  
  .courts-grid {
    grid-template-columns: 1fr;
  }
}
EOF

cd ../..

# Create start script
cat > start.sh << 'EOF'
#!/bin/bash

echo "Starting California Legal Research App..."
echo ""

# Kill any existing processes on our ports
echo "Cleaning up any existing processes..."
lsof -ti:5000 | xargs kill -9 2>/dev/null
lsof -ti:3000 | xargs kill -9 2>/dev/null

# Check if backend dependencies are installed
if [ ! -d "backend/node_modules" ]; then
  echo "Backend dependencies not found. Installing..."
  cd backend && npm install && cd ..
fi

# Check if frontend dependencies are installed
if [ ! -d "frontend/node_modules" ]; then
  echo "Frontend dependencies not found. Installing..."
  cd frontend && npm install && cd ..
fi

# Start backend
echo "Starting backend server..."
cd backend
npm start &
BACKEND_PID=$!
cd ..

# Wait for backend to start
echo "Waiting for backend to start..."
sleep 5

# Start frontend
echo "Starting frontend..."
cd frontend
npm start &
FRONTEND_PID=$!
cd ..

echo ""
echo "================================"
echo "App is starting..."
echo "Backend PID: $BACKEND_PID"
echo "Frontend PID: $FRONTEND_PID"
echo ""
echo "Backend: http://localhost:5000"
echo "Frontend: http://localhost:3000"
echo ""
echo "Press Ctrl+C to stop both servers"
echo "================================"

# Wait for interrupt
trap "kill $BACKEND_PID $FRONTEND_PID 2>/dev/null; exit" INT
wait
EOF

chmod +x start.sh

echo ""
echo "================================================"
echo "[SUCCESS] Setup Complete!"
echo "================================================"
echo ""
echo "[INFO] Project created in: $(pwd)"
echo ""
echo "To start the application, run:"
echo "  cd $PROJECT_DIR"
echo "  ./start.sh"
echo ""
echo "The app will be available at:"
echo "  Frontend: http://localhost:3000"
echo "  Backend: http://localhost:5000"
echo ""
echo "Features included:"
echo "  [OK] California courts filter (Supreme Court & Appeals)"
echo "  [OK] Advanced search filters"
echo "  [OK] Citation search"
echo "  [OK] Date range filtering"
echo "  [OK] Judge search"
echo "  [OK] Case name & docket number search"
echo "  [OK] Relevance scoring"
echo "  [OK] Result highlighting"
echo "  [OK] Direct links to CourtListener"
echo "  [OK] Debug mode"
echo "  [OK] Courts info panel"
echo ""
echo "Your API key has been saved in backend/.env"
echo "================================================"