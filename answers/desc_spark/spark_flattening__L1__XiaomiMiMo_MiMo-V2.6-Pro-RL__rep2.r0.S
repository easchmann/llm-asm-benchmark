/* ------------------------------------------------------------------
   void spark_flattening(long n, const double *q, double *flat);

   x86-64, System V ABI, GNU assembler, AT&T syntax.  No calls are made.

   q[7*(i+3)+v] holds field v of cell i, with i = -3 .. n+2:
       v = 0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
           4 pressure, 5 gamma, 6 internal energy per unit volume.
   Consecutive cells are therefore 56 bytes apart.  Field offsets from
   the base address of a cell j are: p  = +32, u (+x velocity) = +8,
   gamma = +40.  Hence, with base_j = q + 56*j + 168
       p[j-2] = base-80, p[j-1] = base-24, p[j] = base+32,
       p[j+1] = base+88, p[j+2] = base+144,
       u[j-1] = base-48, u[j+1] = base+64, gamma[j] = base+40.

   flat[i] = min over j = i-1, i, i+1 of  f_j,   f_j = 1 if u[j+1]>=u[j-1].
   f_j depends only on cell j, so every f_j (j = -1 .. n) is computed
   exactly once and the three values kept in a rolling register window.
------------------------------------------------------------------- */

        .section        .rodata
        .p2align 3
.Lc_one:        .double 1.0
.Lc_two:        .double 2.0
.Lc_085:        .double 0.85
.Lc_075:        .double 0.75
.Lc_eps:        .double 1.0e-99
.Lc_abs:        .quad   0x7fffffffffffffff

        .text

/* ---------------------------------------------------------------- *
 *  cell_factor
 *  in  : %r8  = address of field 0 of the current cell j
 *  out : %xmm5 = f_j
 *  clobbers %xmm0..%xmm5
 *  constants:
 *      %xmm8  = 0.0        %xmm12 = 0.75
 *      %xmm9  = 1.0        %xmm13 = 0.85
 *      %xmm10 = 2.0        %xmm14 = 1e-99
 *      %xmm11 = 0.85-0.75  %xmm15 = abs mask
 * ---------------------------------------------------------------- */
        .macro  cell_factor
        vmovsd   -80(%r8), %xmm0         /* p[j-2]     */
        vmovsd   32(%r8),  %xmm1         /* p[j]       */
        vmovsd   144(%r8), %xmm2         /* p[j+2]     */
        vmovsd   -24(%r8), %xmm3         /* p[j-1]     */
        vmovsd   88(%r8),  %xmm4         /* p[j+1]     */
        vmovsd   40(%r8),  %xmm5         /* gamma[j]   */

        vsubsd   %xmm3, %xmm4, %xmm4     /* p[j+1]-p[j-1]     */
        vandpd   %xmm15, %xmm4, %xmm4    /* d1                */
        vsubsd   %xmm0, %xmm2, %xmm0     /* p[j+2]-p[j-2]     */
        vandpd   %xmm15, %xmm0, %xmm0    /* d2                */
        vmaxsd   %xmm14, %xmm0, %xmm0    /* max(d2, 1e-99)    */
        vdivsd   %xmm0, %xmm4, %xmm2     /* beta              */
        vmulsd   %xmm1, %xmm5, %xmm0     /* gamma[j]*p[j]     */
        vdivsd   %xmm0, %xmm4, %xmm1     /* z                 */

        /* f = clamp01( (0.85 - beta) / (0.85 - 0.75) )               */
        vsubsd   %xmm2, %xmm13, %xmm3    /* 0.85 - beta              */
        vdivsd   %xmm11, %xmm3, %xmm3    /* / (0.85 - 0.75)          */
        vminsd   %xmm9, %xmm3, %xmm3     /* min(., 1)                */
        vmaxsd   %xmm8, %xmm3, %xmm3     /* max(0, .)                */

        /* f = clamp01( (0.75 - z) / (0.75 - 0.25) )                 */
        vsubsd   %xmm1, %xmm12, %xmm2    /* 0.75 - z                 */
        vmulsd   %xmm10, %xmm2, %xmm2    /* / 0.5  == * 2            */
        vminsd   %xmm9, %xmm2, %xmm2     /* min(., 1)                */
        vmaxsd   %xmm8, %xmm2, %xmm2     /* max(0, .)                */

        vmaxsd   %xmm2, %xmm3, %xmm3     /* max of the two factors   */

        /* u[j+1] < u[j-1] ? max(f,f) : 1                            */
        vmovsd   64(%r8), %xmm0          /* u[j+1]                   */
        vmovsd   -48(%r8), %xmm1         /* u[j-1]                   */
        vcmpltsd %xmm1, %xmm0, %xmm0     /* mask = (u[j+1] < u[j-1]) */
        vblendvpd %xmm0, %xmm3, %xmm9, %xmm5   /* f_j */
        .endm

        .globl  spark_flattening
        .type   spark_flattening, @function
        .p2align 4
spark_flattening:
        test    %rdi, %rdi
        jle     .Ldone

        /* constant set-up */
        vxorpd   %xmm8, %xmm8, %xmm8             /* 0.0            */
        vmovsd   .Lc_one(%rip), %xmm9             /* 1.0            */
        vmovsd   .Lc_two(%rip), %xmm10            /* 2.0            */
        vmovsd   .Lc_075(%rip), %xmm12            /* 0.75           */
        vmovsd   .Lc_085(%rip), %xmm13            /* 0.85           */
        vsubsd   %xmm12, %xmm13, %xmm11           /* 0.85 - 0.75    */
        vmovsd   .Lc_eps(%rip), %xmm14            /* 1e-99          */
        vmovsd   .Lc_abs(%rip), %xmm15            /* abs mask       */

        /* %xmm6 = f_{i-1}, %xmm7 = f_i  (rolling window)            */
        lea      112(%rsi), %r8          /* base of cell j = -1      */
        cell_factor                     /* f_{-1}                   */
        vmovapd  %xmm5, %xmm6
        addq     $56, %r8                /* cell j = 0               */
        cell_factor                     /* f_0                      */
        vmovapd  %xmm5, %xmm7

        movq     %rdi, %rcx
        .p2align 4
.Lloop:
        addq     $56, %r8                /* cell j = i+1             */
        cell_factor                     /* f_{i+1} in %xmm5         */

        vmovapd  %xmm6, %xmm0            /* min(f_{i-1},f_i,f_{i+1}) */
        vminsd   %xmm7, %xmm0, %xmm0
        vminsd   %xmm5, %xmm0, %xmm0
        vmovsd   %xmm0, (%rdx)           /* flat[i] = m             */

        vmovapd  %xmm7, %xmm6
        vmovapd  %xmm5, %xmm7
        addq     $8, %rdx
        decq     %rcx
        jne      .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section        .note.GNU-stack,"",@progbits
