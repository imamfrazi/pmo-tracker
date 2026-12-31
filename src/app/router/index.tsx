import { createBrowserRouter } from 'react-router'

import AppLayout from '../layouts/AppLayout'
import DashboardPage from '../../pages/DashboardPage'
import ProjectsPage from '../../pages/ProjectsPage'
import WeeklyUpdatesPage from '../../pages/WeeklyUpdatesPage'
import ReviewsPage from '../../pages/ReviewsPage'

export const router = createBrowserRouter([
  {
    path: '/',
    element: <AppLayout />,
    children: [
      {
        index: true,
        element: <DashboardPage />,
      },
      {
        path: 'projects',
        element: <ProjectsPage />,
      },
      {
        path: 'weekly-updates',
        element: <WeeklyUpdatesPage />,
      },
      {
        path: 'reviews',
        element: <ReviewsPage />,
      },
    ],
  },
])
