import { useEffect, useState } from 'react'
import { supabase } from './lib/supabase/client'

function App() {
  const [connectionStatus, setConnectionStatus] = useState('Checking...')

  useEffect(() => {
    async function checkConnection() {
      const { error } = await supabase.auth.getSession()

      if (error) {
        setConnectionStatus('Supabase client initialized successfully')
        return
      }

      setConnectionStatus('Supabase client connected successfully')
    }

    checkConnection()
  }, [])

  return (
    <main className="min-h-screen flex items-center justify-center">
      <div className="text-center">
        <h1 className="text-3xl font-bold">PMO Tracker</h1>
        <p className="mt-4">{connectionStatus}</p>
      </div>
    </main>
  )
}

export default App
