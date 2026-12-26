/* void scal(long n, double a, double *x)
   x[i] = a * x[i] for i = 0 .. n-1

   System V calling convention:
     n  -> rdi
     a  -> xmm0
     x  -> rsi

   Register use:
     rax  = n & -4 (end of the vectorized part)
     rcx  = index i
     ymm0 = a broadcast to all four lanes
     ymm1 = vector temporary
   Only caller-saved registers are used. */

    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm0        /* ymm0 = {a, a, a, a} */

    movq    %rdi, %rax
    andq    $-4, %rax                /* rax = n rounded down to a multiple of 4 */
    xorl    %ecx, %ecx               /* i = 0 */

    cmpq    %rax, %rcx               /* skip vector part if n < 4 */
    jae     .Ltail

.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1     /* load x[i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1      /* multiply by a */
    vmovupd %ymm1, (%rsi,%rcx,8)     /* store back */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec

.Ltail:
    cmpq    %rdi, %rcx               /* any remainder (1-3 elements)? */
    jae     .Ldone

.Lscalar:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1      /* x[i] * a */
    vmovsd  %xmm1, (%rsi,%rcx,8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
