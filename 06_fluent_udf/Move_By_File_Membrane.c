// === GITHUB REPO FILE LOCATIONS (Move_By_File_Membrane.c) ===
// INPUT  : Trajectory_Matrix.dat (A5 output, or the substitute matrix
//          Trajectory_Matrix_RBF_Substitute_T01_to_T27.dat),
//          both in outputs/04_mapped_fluent_csv/; copy into the Fluent working directory.
//          Expected size: 28 rows x 3903 columns (1 node-ID header row + T01-T27; 1301 nodes).
// OUTPUT : none written to disk; moves the membrane nodes in the Fluent case.
//
// Acknowledgment: the substitute trajectory matrix and the code that generated it
// are owned by M.D. Ajwad Mohimin, PhD Student, Biomedical Department, TAMU.

#include "udf.h"
#include "unsteady.h"
#include "dynamesh_tools.h"
int Nrs = 28;    // number of rows in file = 1 header row (node IDs) + 27 timesteps (T01-T27)
int Ncl = 3903;  // number of columns in file = Nnodes * 3 (X,Y,Z values); 1301 nodes
double **Crd;  // Holds the coordinates

DEFINE_ON_DEMAND(Move_By_Membranedod)
{
	FILE* fp;  // Pointer to the file with the nodal coordinates
	// INPUT: Trajectory_Matrix.dat, the trajectory matrix from
	// 05_trajectory_matrix (A5 output in outputs/04_mapped_fluent_csv/, or the
	// substitute matrix Trajectory_Matrix_RBF_Substitute_T01_to_T27.dat kept in the same folder).
	// Place it in the Fluent working directory (relative path).
	char filename[] = "Trajectory_Matrix.dat";
	Message(filename);
	fp = fopen(filename,"r");
	if ( fp!=NULL )
	{
		#if !RP_NODE
			Message("...");
			Message("Read moving boundary file...");
			Message("...\n");
		#endif
	}
	else
	{
		#if !RP_NODE
			Message(filename);
			Message("\n");
			Message("Error opening file...");
			Message("\n");
		#endif
	}

	Crd = malloc(Nrs * sizeof *Crd);// allocate space for the row pointers
	Crd[0] = malloc(Ncl * Nrs * sizeof **Crd); // allocate space for column blocks
		for (int i=1;i<Nrs;i++)
			Crd[i] = Crd[i-1] + Ncl;

	for (int r = 0; r < Nrs; ++r)
		for (int c = 0; c < Ncl; ++c)
			fscanf(fp, "%lf", &Crd[r][c]);  // read in the coordinates 
	//printf("%i,%i\n", Nrs,Ncl);
	Message("\nSuccessfully read file, node[1][1] = %lf\n, Nrs = %i, Ncl = %i\n",Crd[2][2],Nrs,Ncl);
	fclose(fp);  // close the file
}

DEFINE_GRID_MOTION(Move_By_File_Membranegm, domain, dt, time, dtime)
{
	Thread *tf = DT_THREAD(dt);
	face_t f;
	Node *v;
	int n,ii,TT;

	SET_DEFORMING_THREAD_FLAG(THREAD_T0(tf));

	begin_f_loop(f, tf)
	{
		f_node_loop(f, tf, n)
		{
			v = F_NODE(f, tf, n);
			if (NODE_POS_NEED_UPDATE(v))
			{
				//v = F_NODE(f, tf, n);

				for (ii = 0;ii<Ncl;ii+=3) // +3 for 3 dimensions
				{
					if (Crd[0][ii]==NODE_ID(v))
					break;
				} 

				TT = (int) (time/dtime)%(Nrs-1)+1; 	
				NODE_X(v) = Crd[TT][ii];  // Update the Node values
				NODE_Y(v) = Crd[TT][ii+1];
				NODE_Z(v) = Crd[TT][ii+2];
				Message("Time=%i, Col_number=%i, x_pos=%lf, y_pos=%lf,z_pos=%lf\n",TT,ii,NODE_X(v),NODE_Y(v),NODE_Z(v));
				NODE_POS_UPDATED(v);
			}
		}
	}

	end_f_loop(f, tf);
}
