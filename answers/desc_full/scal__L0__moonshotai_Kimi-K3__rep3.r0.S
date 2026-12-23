/* void scal(long n, double a, double *x)
 *
 *     for (long i = 0; i < n; i++)
 *         x[i] = a * x[i];
 *
 * System V AMD64 ABI:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Lret

    xorl    %eax, %eax              /* i = 0                          */
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = n rounded down to mult 4 */
    je      .Lscalar_loop           /* n < 4: scalar only             */

    /* broadcast a into all four lanes of ymm0
       (low lane of xmm0 still holds a afterwards)                  */
    vunpcklpd %xmm0, %xmm0, %xmm0   /* xmm0 = [a, a]                  */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0 /* ymm0 = [a, a, a, a]        */

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1     /* ymm1 = ymm1 * a                */
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    cmpq    %rdi, %rax              /* any leftover elements?         */
    jae     .Ldone

.Lscalar_loop:                      /* handles n % 4 tail (or n < 4)  */
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     /* xmm1 = xmm1 * a                */
    vmovsd  %xmm1, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
.Lret:
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
