/*
 * void scal(long n, double a, double *x)
 *
 * AT&T syntax, System V AMD64 ABI (Linux).
 * n: %rdi, a: %xmm0 (low double), x: %rsi
 *
 * Vector loop: processes 4 doubles at a time with AVX (256-bit),
 * tail: scalar mulsd/sd on remaining 1-3 elements.
 */
    .text
    .globl scal
    .type  scal, @function
scal:
    /* rax = n & -4  (number of elements handled by vector loop) */
    movq   %rdi, %rax
    andq   $-4, %rax

    /* ymm0 = {a,a,a,a}; AVX2 register-form broadcast */
    vbroadcastsd %xmm0, %ymm0

    xorl   %ecx, %ecx                 /* i = 0 */

.Lvec_loop:
    cmpq   %rax, %rcx
    jae    .Lscalar_part              /* i >= n&-4 -> scalar tail */

    vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)

    addq   $4, %rcx
    jmp    .Lvec_loop

.Lscalar_part:
    cmpq   %rdi, %rcx
    jae    .Ldone                     /* i >= n -> finished */

    vmulsd (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)

    incq   %rcx
    jmp    .Lscalar_part

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
