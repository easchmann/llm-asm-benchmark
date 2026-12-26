/*  spark_rkupdate — RK stage update for a 1D finite-volume sweep.

    void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                        double dt, double dx, double c1, double c2, double c3,
                        double smalldens, double smalle)

    System V AMD64: n -> rdi, s0 -> rsi, s -> rdx, flux -> rcx
                    dt -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3,
                    c3 -> xmm4, smalldens -> xmm5, smalle -> xmm6

    Per cell i:   W[k] = c1*U0[k] + c2*Us[k] - c3*((dt/dx)*(fR[k]-fL[k])), k=0..4
                  rho' = max(W[0], smalldens)
                  v'   = W[1..3]/rho'
                  E'   = max(W[4]/rho', smalle)
                  e'   = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)

    Uses SSE/AVX/AVX2 only (no FMA, no AVX-512), no calls, no overlap assumptions
    beyond what is documented, no out-of-bounds reads.
*/

        .text
        .p2align 4
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        /* persistent scalars/vectors:
              xmm8/ymm8  = c1 broadcast
              xmm9/ymm9  = c2 broadcast
              xmm10/ymm10= dt/dx broadcast
              xmm11/ymm11= c3 broadcast
              xmm12      = 0.5
              xmm13      = smalle
              xmm14      = smalldens                                    */

        vdivsd       %xmm1, %xmm0, %xmm10     /* xmm10 = dt/dx            */
        vbroadcastsd %xmm10, %ymm10           /* dt/dx in all lanes       */
        vbroadcastsd %xmm2, %ymm8             /* c1                       */
        vbroadcastsd %xmm3, %ymm9             /* c2                       */
        vbroadcastsd %xmm4, %ymm11            /* c3                       */
        vmovapd      %xmm5, %xmm14            /* smalldens                */
        vmovapd      %xmm6, %xmm13            /* smalle                   */

        /* build the 0.5 constant in a register (exact: 1.0 / 2.0)        */
        mov          $1, %eax
        vcvtsi2sd    %eax, %xmm15, %xmm12     /* 1.0                      */
        vmovapd      %xmm12, %xmm15
        vaddsd       %xmm12, %xmm12, %xmm12   /* 2.0                      */
        vdivsd       %xmm12, %xmm15, %xmm12   /* 0.5                      */

        mov          %rdi, %r10               /* cell counter             */

        .p2align 5
.Lloop:
        /* ---- U0[1..4] = rho0 * (vx0, vy0, vz0, E0) -------------------- */
        vmovsd       (%rsi), %xmm0            /* rho0                     */
        vbroadcastsd %xmm0, %ymm2
        vmovupd      8(%rsi), %ymm1           /* vx0, vy0, vz0, E0        */
        vmulpd       %ymm2, %ymm1, %ymm1      /* U0[1..4]                 */

        /* ---- Us[1..4] = rho * (vx, vy, vz, E)  (e is never read) ------ */
        vmovsd       (%rdx), %xmm0            /* rho                      */
        vbroadcastsd %xmm0, %ymm2
        vmovupd      8(%rdx), %ymm4           /* vx, vy, vz, E            */
        vmulpd       %ymm2, %ymm4, %ymm4      /* Us[1..4]                 */

        /* ---- flux contribution, components 1..4 ----------------------- */
        vmovupd      8(%rcx), %ymm6           /* fL[1..4]                 */
        vmovupd      48(%rcx), %ymm7          /* fR[1..4]                 */
        vsubpd       %ymm6, %ymm7, %ymm6      /* fR - fL                  */
        vmulpd       %ymm10, %ymm6, %ymm6     /* (dt/dx)*(fR-fL)          */
        vmulpd       %ymm11, %ymm6, %ymm6     /* c3 * (dt/dx)*(fR-fL)     */
        vmulpd       %ymm8, %ymm1, %ymm1      /* c1*U0[1..4]              */
        vmulpd       %ymm9, %ymm4, %ymm4      /* c2*Us[1..4]              */
        vaddpd       %ymm4, %ymm1, %ymm1      /* c1*U0 + c2*Us            */
        vsubpd       %ymm6, %ymm1, %ymm1      /* W[1..4]                  */

        /* ---- component 0 (mass) --------------------------------------- */
        vmovsd       (%rsi), %xmm0            /* rho0                     */
        vmovsd       (%rdx), %xmm3            /* rho                      */
        vmovsd       (%rcx), %xmm6            /* fL0                      */
        vmovsd       40(%rcx), %xmm5          /* fR0                      */
        vsubsd       %xmm6, %xmm5, %xmm5      /* fR0 - fL0                */
        vmulsd       %xmm10, %xmm5, %xmm5     /* (dt/dx)*(fR0-fL0)        */
        vmulsd       %xmm11, %xmm5, %xmm5     /* c3 * (dt/dx)*(fR0-fL0)   */
        vmulsd       %xmm8, %xmm0, %xmm0      /* c1*rho0                  */
        vmulsd       %xmm9, %xmm3, %xmm3      /* c2*rho                   */
        vaddsd       %xmm3, %xmm0, %xmm0      /* c1*rho0 + c2*rho         */
        vsubsd       %xmm5, %xmm0, %xmm0      /* W0                       */
        vmaxsd       %xmm14, %xmm0, %xmm0     /* rho' = max(W0, smalldens)*/

        /* ---- divide momentum/energy components by rho' ----------------- */
        vbroadcastsd %xmm0, %ymm2
        vdivpd       %ymm2, %ymm1, %ymm1      /* W[1..4]/rho'             */

        /* ---- extract new velocities and total energy ------------------- */
        vextractf128 $1, %ymm1, %xmm4         /* [vz', W4/rho']           */
        vextractf128 $0, %ymm1, %xmm5         /* [vx', vy']               */
        vmovapd      %xmm5, %xmm7             /* copy for storing vx',vy' */
        vpermilpd    $1, %xmm4, %xmm6         /* low = W4/rho'            */
        vmaxsd       %xmm13, %xmm6, %xmm6     /* E' = max(W4/rho', smalle)*/
        vpermilpd    $0, %xmm4, %xmm4         /* [vz', vz']               */

        /* ---- store rho', vx', vy', vz', E' ------------------------------ */
        vmovsd       %xmm0, (%rdx)            /* rho'                     */
        vmovupd      %xmm7, 8(%rdx)           /* vx', vy'                 */
        vmovsd       %xmm4, 24(%rdx)          /* vz'                      */
        vmovsd       %xmm6, 32(%rdx)          /* E'                       */

        /* ---- internal energy e' ---------------------------------------- */
        vmulpd       %xmm5, %xmm5, %xmm5      /* vx'^2, vy'^2             */
        vhaddpd      %xmm5, %xmm5, %xmm5      /* vx'^2 + vy'^2            */
        vmulsd       %xmm4, %xmm4, %xmm4      /* vz'^2                    */
        vaddsd       %xmm4, %xmm5, %xmm5      /* vx'^2+vy'^2+vz'^2        */
        vmulsd       %xmm12, %xmm5, %xmm5     /* 0.5*(...)                */
        vsubsd       %xmm5, %xmm6, %xmm6      /* E' - 0.5*(...)           */
        vmaxsd       %xmm13, %xmm6, %xmm6     /* e' = max(..., smalle)    */
        vmovsd       %xmm6, 40(%rdx)          /* e'                       */

        /* ---- advance pointers ------------------------------------------ */
        add          $48, %rsi
        add          $48, %rdx
        add          $40, %rcx
        dec          %r10
        jne          .Lloop

        vzeroupper
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@prologue
