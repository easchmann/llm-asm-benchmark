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
    mov     rcx, rdi                 /* rcx = loop counter (n)          */
    xor     eax, eax                 /* rax = 7*i (index in q units)    */
    test    rcx, rcx
    jz      .Ldone                   /* guard (n >= 1 guaranteed)       */

.Lloop:
    /* ---- d1 = |p[i+1] - p[i-1]| ------------------------------------
       p[i+1] = q[7i+25],  p[i-1] = q[7i+11]                            */
    movsd   xmm0, [rip + .LCabs]     /* xmm0 = abs mask (low 64b)       */
    movsd   xmm1, [rsi + rax*8 + 200]
    movsd   xmm2, [rsi + rax*8 + 88]
    subsd   xmm1, xmm2
    andpd   xmm1, xmm0               /* xmm1 = d1                       */

    /* ---- d2 = max(|p[i+2] - p[i-2]|, 1e-99) --------------------------
       p[i+2] = q[7i+32],  p[i-2] = q[7i+4]                             */
    movsd   xmm2, [rsi + rax*8 + 256]
    movsd   xmm3, [rsi + rax*8 + 32]
    subsd   xmm2, xmm3
    andpd   xmm2, xmm0               /* |d2|                            */
    movsd   xmm0, [rip + .LCeps]
    maxsd   xmm2, xmm0               /* xmm2 = max(d2, 1e-99)           */

    /* ---- b = d1 / denom -------------------------------------------- */
    movsd   xmm0, xmm1
    divsd   xmm0, xmm2               /* xmm0 = b                        */

    /* ---- a = max(0, min(1, (0.85 - b)/0.10)) ----------------------- */
    movsd   xmm4, [rip + .LC085]
    subsd   xmm4, xmm0
    divsd   xmm4, [rip + .LC010]
    movsd   xmm5, [rip + .LCone]
    minsd   xmm4, xmm5
    xorpd   xmm5, xmm5               /* 0.0                             */
    maxsd   xmm4, xmm5               /* xmm4 = a                        */

    /* ---- z = d1 / (gamma[i] * p[i]) ---------------------------------
       gamma[i] = q[7i+19], p[i] = q[7i+18]                             */
    movsd   xmm2, [rsi + rax*8 + 152]
    movsd   xmm3, [rsi + rax*8 + 144]
    mulsd   xmm2, xmm3
    divsd   xmm1, xmm2               /* xmm1 = z                        */

    /* ---- f = 1;  if (u[i+1] < u[i]) f = max(a, min(1,(0.75-z)/0.5))
       u[i]   = q[7i+15]
       u[i+1] = q[7i+22]                                               */
    movsd   xmm6, [rsi + rax*8 + 120]
    movsd   xmm7, [rsi + rax*8 + 176]
    movsd   xmm5, [rip + .LCone]     /* f = 1                           */
    comisd  xmm7, xmm6               /* compare u[i+1] with u[i]        */
    jnb     .Lstore                  /* u[i+1] >= u[i] -> f stays 1     */

    movsd   xmm5, [rip + .LC075]
    subsd   xmm5, xmm1               /* 0.75 - z                        */
    divsd   xmm5, [rip + .LC050]     /* (0.75 - z)/0.50                 */
    minsd   xmm5, [rip + .LCone]     /* min(1, ...)                     */
    maxsd   xmm4, xmm5               /* max(a, ...)                     */
    movaps  xmm5, xmm4               /* f                               */

.Lstore:
    /* f is already in [0,1] in every path, so flat[i] = min(1, f) = f */
    movsd   [rdx], xmm5
    add     rdx, 8                   /* next output element             */
    add     rax, 7                   /* next cell (7 q-entries)         */
    dec     rcx
    jnz     .Lloop

.Ldone:
    ret
    .size   ni_flattening, . - ni_flattening

    .section .rodata
    .align 8
.LCabs:  .quad  0x7fffffffffffffff   /* |x| mask for one double         */
.LCeps:  .double 1e-99
.LC085:  .double 0.85
.LC010:  .double 0.10
.LC075:  .double 0.75
.LC050:  .double 0.50
.LCone:  .double 1.0
