import { Button } from "@/components/ui/button"

function App() {
  return (
    <main className="min-h-screen bg-slate-950 flex items-center justify-center">
      <div className="text-center space-y-4">
        <h1 className="text-4xl font-bold text-white">
          PMO Tracker
        </h1>

        <p className="text-slate-400">
          Project Portfolio & Performance Monitoring System
        </p>

        <Button>
          Test shadcn/ui
        </Button>
      </div>
    </main>
  )
}

export default App
