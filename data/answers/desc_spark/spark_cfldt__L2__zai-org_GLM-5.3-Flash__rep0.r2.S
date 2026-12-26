/* double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * Computes the CFL-limited timestep:
 *   For each cell i (0 <= i < n), with rho = q[7i], u = q[7i+1],
 *   p = q[7i+4], gamma = q[7i+5]:
 *       a_i^2 = gamma_i * p_i / rho_i
 *       s_i = |u_i| + sqrt(a_i^2)
 *       R_i = s_i * (1/dx)
 *   R* = max(0, max_i R_i)
 *   result = cfl / R*  if R* != 0, else DBL_MAX
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses only SSE2 instructions, calls no external functions.
 */

    .section .rodata.cst16,"aM",@progbits,16
    .align 16
.Lone:
    .double 1.0                     /* constant 1.0 */
    .quad 0                         /* padding to 16 bytes */
.Labs_mask:
    .quad 0x7fffffffffffffff        /* abs mask for low double */
    .quad 0                         /* abs mask for high double (unused) */
.Ldbl_max:
    .quad 0x7fefffffffffffff        /* DBL_MAX */
    .quad 0

    .text
    .globl spark_cfldt
    .type  spark_cfldt,@function
spark_cfldt:
    /* Inputs:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl           */
    /* Scratch: rax, rdx, xmm2-xmm6 (all caller-saved)            */

    movsd .Lone(%rip), %xmm3        /* xmm3 = 1.0                */
    divsd %xmm0, %xmm3              /* xmm3 = lambda = 1/dx      */

    pxor  %xmm2, %xmm2              /* xmm2 = R* = 0             */

    /* end pointer: rdx = q + 56*n  (7 doubles per cell)           */
    imulq $56, %rdi, %rax
    leaq  (%rsi,%rax), %rdx

.Lloop:
    movsd 8(%rsi), %xmm4            /* xmm4 = u_i                */
    andpd .Labs_mask(%rip), %xmm4   /* xmm4 = |u_i|              */
    movsd 40(%rsi), %xmm5           /* xmm5 = gamma_i            */
    mulsd 32(%rsi), %xmm5           /* xmm5 = gamma_i * p_i      */
    divsd (%rsi), %xmm5             /* xmm5 = a_i^2              */
    sqrtsd %xmm5, %xmm5             /* xmm5 = a_i                */
    addsd %xmm4, %xmm5              /* xmm5 = s_i = |u_i| + a_i  */
    mulsd %xmm3, %xmm5              /* xmm5 = R_i = s_i * lambda */
    maxsd %xmm5, %xmm2              /* R* = max(R*, R_i)         */
    addq  $56, %rsi
    cmpq  %rdx, %rsi
    jb    .Lloop

    /* if R* == 0 return DBL_MAX, else return cfl / R*             */
    pxor  %xmm6, %xmm6
    ucomisd %xmm2, %xmm6            /* compare 0 with R*         */
    je    .Lzero
    divsd %xmm2, %xmm1              /* xmm1 = cfl / R*           */
    movapd %xmm1, %xmm0
    ret
.Lzero:
    movsd .Ldbl_max(%rip), %xmm0    /* xmm0 = DBL_MAX            */
    ret

    .size spark_cfldt, .-spark_cfldt
