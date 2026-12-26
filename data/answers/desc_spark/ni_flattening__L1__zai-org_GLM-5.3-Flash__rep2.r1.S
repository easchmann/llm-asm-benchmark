/*
 * ni_flattening: compute the flattening coefficients for n cells.
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q holds 7 doubles per cell for cells -2 .. n+1:
 *   [density, vx, vy, vz, pressure, gamma, internal energy]
 * cell i component v is q[7*(i+2)+v].
 * flat receives one coefficient per cell i in 0..n-1.
 */

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi                 /* guard (n >= 1 guaranteed)   */
    je      .Ldone
    movq    %rdi, %rcx                 /* rcx = loop counter (n)      */
    xorl    %eax, %eax                 /* rax = 7*i (q-units per cell)*/
    movsd   .LCabs(%rip), %xmm8        /* xmm8 = |x| mask             */

.Lloop:
    /* ---- d1 = |p[i+1] - p[i-1]| ------------------------------------
       p[i+1] = q[7i+25] -> 200+56i,  p[i-1] = q[7i+11] -> 88+56i      */
    movsd   200(%rsi,%rax,8), %xmm0
    subsd   88(%rsi,%rax,8), %xmm0     /* xmm0 = p[i+1] - p[i-1]      */
    andpd   %xmm8, %xmm0               /* xmm0 = d1                   */

    /* ---- d2 = max(|p[i+2] - p[i-2]|, 1e-99) -------------------------
       p[i+2] = q[7i+32] -> 256+56i,  p[i-2] = q[7i+4] -> 32+56i       */
    movsd   256(%rsi,%rax,8), %xmm1
    subsd   32(%rsi,%rax,8), %xmm1     /* xmm1 = p[i+2] - p[i-2]      */
    andpd   %xmm8, %xmm1               /* xmm1 = |d2|                 */
    movsd   .LCeps(%rip), %xmm2
    maxsd   %xmm2, %xmm1               /* xmm1 = max(|d2|, 1e-99)     */

    /* ---- b = d1 / denom -------------------------------------------- */
    movaps  %xmm0, %xmm3
    divsd   %xmm1, %xmm3               /* xmm3 = b                    */

    /* ---- a = max(0, min(1, (0.85 - b)/0.10)) ----------------------- */
    movsd   .LC085(%rip), %xmm2
    subsd   %xmm3, %xmm2               /* 0.85 - b                    */
    movsd   .LC010(%rip), %xmm4
    divsd   %xmm4, %xmm2               /* (0.85 - b)/0.10             */
    movsd   .LCone(%rip), %xmm4
    minsd   %xmm4, %xmm2               /* min(1, ...)                 */
    xorps   %xmm5, %xmm5               /* 0.0                         */
    maxsd   %xmm5, %xmm2               /* xmm2 = a                    */

    /* ---- z = d1 / (gamma[i] * p[i]) ---------------------------------
       gamma[i] = q[7i+19] -> 152+56i, p[i] = q[7i+18] -> 144+56i      */
    movsd   152(%rsi,%rax,8), %xmm1
    mulsd   144(%rsi,%rax,8), %xmm1    /* gamma[i] * p[i]             */
    divsd   %xmm1, %xmm0               /* xmm0 = z                    */

    /* ---- f = 1; if (u[i+1] < u[i]) f = max(a, min(1,(0.75-z)/0.5))
       u[i+1] = q[7i+22] -> 176+56i,  u[i] = q[7i+15] -> 120+56i       */
    movsd   176(%rsi,%rax,8), %xmm6
    movsd   120(%rsi,%rax,8), %xmm7
    movsd   .LCone(%rip), %xmm3        /* f = 1                       */
    comisd  %xmm7, %xmm6               /* compare u[i+1] with u[i]    */
    jnb     .Lstore                    /* u[i+1] >= u[i] -> f stays 1 */

    movsd   .LC075(%rip), %xmm4
    subsd   %xmm0, %xmm4               /* 0.75 - z                    */
    movsd   .LC050(%rip), %xmm5
    divsd   %xmm5, %xmm4               /* (0.75 - z)/0.50             */
    movsd   .LCone(%rip), %xmm5
    minsd   %xmm5, %xmm4               /* min(1, ...)                 */
    maxsd   %xmm2, %xmm4               /* max(a, ...)                 */
    movaps  %xmm4, %xmm3               /* f                           */

.Lstore:
    /* f is already in [0,1] in every path, so flat[i] = min(1, f)     */
    minsd   .LCone(%rip), %xmm3
    movsd   %xmm3, (%rdx)
    addq    $8, %rdx                   /* next output element         */
    addq    $7, %rax                   /* next cell (7 q-entries)     */
    decq    %rcx
    jnz     .Lloop

.Ldone:
    ret
    .size   ni_flattening, . - ni_flattening

    .section .rodata
    .align 8
.LCabs:  .quad  0x7fffffffffffffff   /* |x| mask for one double       */
.LCeps:  .double 1e-99
.LC085:  .double 0.85
.LC010:  .double 0.10
.LC075:  .double 0.75
.LC050:  .double 0.50
.LCone:  .double 1.0
