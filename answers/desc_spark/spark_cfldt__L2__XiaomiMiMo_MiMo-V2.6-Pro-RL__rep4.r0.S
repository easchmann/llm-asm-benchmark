/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * Cell layout (7 doubles per cell, i-th cell at q + 7*i):
 *   0: density rho        1: x-velocity u     2: y-velocity     3: z-velocity
 *   4: pressure p         5: gamma            6: internal energy per volume
 *
 *   a_i^2 = gamma_i * p_i / rho_i
 *   s_i   = |u_i| + sqrt(a_i^2)
 *   R_i   = s_i * lambda ,  lambda = 1/dx
 *   R*    = max(0, max_i R_i)          (sequential strict-greater maximum)
 *   result = cfl / R*  if R* != 0,  else DBL_MAX
 *
 * System V AMD64 ABI:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, result in xmm0.
 * Leaf function: only caller-saved registers are used, no stack frame needed.
 */

        .text
        .p2align 4,,15
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        .cfi_startproc

        /* n >= 1 per specification; guard anyway (n <= 0 -> R* = 0 -> DBL_MAX) */
        test    %rdi, %rdi
        jle     .Lret_max

        vmovsd  .Lone(%rip), %xmm2
        vdivsd  %xmm0, %xmm2, %xmm2        /* xmm2 = lambda = 1.0 / dx          */
        vxorpd  %xmm3, %xmm3, %xmm3        /* xmm3 = R* = 0.0                   */

        mov     %rsi, %r8                  /* running pointer into q            */
        mov     %rdi, %r9                  /* number of cells left              */

        .p2align 4
.Lloop:
        vmovsd  (%r8), %xmm4               /* rho                               */
        vmovsd  8(%r8), %xmm5              /* u (x-velocity)                    */
        vmovsd  32(%r8), %xmm6             /* p                                 */
        vmovsd  40(%r8), %xmm7             /* gamma                             */
        vandpd  .Labsmask(%rip), %xmm5, %xmm5   /* |u|                          */

        vmulsd  %xmm7, %xmm6, %xmm6        /* gamma * p                         */
        vdivsd  %xmm4, %xmm6, %xmm6        /* a^2 = gamma * p / rho             */
        vsqrtsd %xmm6, %xmm6, %xmm6        /* a = sqrt(a^2)                     */
        vaddsd  %xmm6, %xmm5, %xmm5        /* s = |u| + a                       */
        vmulsd  %xmm2, %xmm5, %xmm5        /* R_i = s * lambda                  */

        vucomisd %xmm3, %xmm5              /* is R_i > R* ?                     */
        jbe     .Lkeep                     /* no (<= or unordered): keep R*     */
        vmovapd %xmm5, %xmm3               /* R* = R_i                          */
.Lkeep:
        add     $56, %r8                   /* next cell (7 doubles)             */
        dec     %r9
        jnz     .Lloop

        vxorpd  %xmm4, %xmm4, %xmm4
        vucomisd %xmm4, %xmm3              /* R* == 0 ?                         */
        je      .Lret_max

        vdivsd  %xmm3, %xmm1, %xmm0        /* xmm0 = cfl / R*                   */
        ret

.Lret_max:
        vmovsd  .Ldblmax(%rip), %xmm0      /* DBL_MAX                           */
        ret

        .cfi_endproc
        .size   spark_cfldt, .-spark_cfldt


        .section .rodata
        .align 32
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
        .quad   0x3ff0000000000000          /* 1.0                              */
.Ldblmax:
        .quad   0x7fefffffffffffff          /* DBL_MAX                          */

        .section .note.GNU-stack,"",@progbits
