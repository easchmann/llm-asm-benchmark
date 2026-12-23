/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl);
 *
 * System V AMD64:  rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl, result in xmm0
 *
 * Cell layout (7 doubles, 56 bytes):
 *   +0  rho      +8  u (x-velocity)   +16 v   +24 w
 *   +32 p        +40 gamma            +48 internal energy
 */

    .text
    .p2align 4
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movapd  %xmm1, %xmm7                /* xmm7 = cfl                                */
    movsd   .Lone(%rip), %xmm5
    divsd   %xmm0, %xmm5                /* xmm5 = lambda = 1.0 / dx                  */
    movdqu  .Lmask_abs(%rip), %xmm4     /* xmm4 = |x| mask                           */
    xorpd   %xmm6, %xmm6                /* xmm6 = R* = 0                             */

    test    %rdi, %rdi
    jle     .Ldone                      /* n <= 0 (outside spec): R* stays 0         */

    mov     %rsi, %rax                  /* rax = pointer to current cell             */
    mov     %rdi, %rcx                  /* rcx = remaining cells                     */

    .p2align 4
.Lloop:
    movsd   8(%rax), %xmm0              /* u (x-velocity)                            */
    andpd   %xmm4, %xmm0                /* |u|                                       */
    movsd   32(%rax), %xmm1             /* p                                         */
    mulsd   40(%rax), %xmm1             /* p * gamma                                 */
    divsd   (%rax), %xmm1               /* a^2 = gamma * p / rho                     */
    sqrtsd  %xmm1, %xmm1                /* sqrt(a^2)                                 */
    addsd   %xmm1, %xmm0                /* s = |u| + sqrt(a^2)                       */
    mulsd   %xmm5, %xmm0                /* R = s * lambda                            */
    maxsd   %xmm0, %xmm6                /* R* = max(R*, R)                           */
    add     $56, %rax
    dec     %rcx
    jnz     .Lloop

.Ldone:
    /* R* == 0  ->  DBL_MAX  else  cfl / R* */
    pxor    %xmm2, %xmm2
    ucomisd %xmm2, %xmm6
    je      .Lzero
    movapd  %xmm7, %xmm0
    divsd   %xmm6, %xmm0                /* cfl / R*                                  */
    ret

.Lzero:
    movsd   .Ldbl_max(%rip), %xmm0      /* DBL_MAX                                   */
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Lmask_abs:
    .quad   0x7FFFFFFFFFFFFFFF          /* clear sign bit                            */
    .quad   0x7FFFFFFFFFFFFFFF
    .align 8
.Lone:
    .quad   0x3FF0000000000000          /* 1.0                                       */
.Ldbl_max:
    .quad   0x7FEFFFFFFFFFFFFF          /* DBL_MAX = 1.7976931348623157e308          */

    .section .note.GNU-stack,"",@progbits
