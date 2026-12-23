/* scal: void scal(long n, double a, double *x)
 * for (long i = 0; i < n; i++)  x[i] = a * x[i];
 *
 * System V: n in rdi, a in xmm0, x in rsi.
 * AVX2 4-wide double loop with a scalar VEX-encoded tail.
 */

    .text
    .globl scal
    .type scal, @function
scal:
    vbroadcastsd  %xmm0, %ymm0          /* ymm0 = {a, a, a, a} */
    xorl          %ecx, %ecx            /* i = 0 */
    movq          %rdi, %rax
    andq          $-4, %rax             /* rax = n & -4: end of vector part */

.Lvec_loop:
    cmpq          %rax, %rcx
    jge           .Ltail_loop
    vmovupd       (%rsi,%rcx,8), %ymm1  /* x[i..i+3] */
    vmulpd        %ymm0, %ymm1, %ymm1   /* a * x[i..i+3] */
    vmovupd       %ymm1, (%rsi,%rcx,8)  /* store back */
    addq          $4, %rcx
    jmp           .Lvec_loop

.Ltail_loop:
    cmpq          %rdi, %rcx
    jge           .Ldone
    vmovsd        (%rsi,%rcx,8), %xmm1  /* x[i] */
    vmulsd        %xmm0, %xmm1, %xmm1   /* a * x[i] */
    vmovsd        %xmm1, (%rsi,%rcx,8)  /* store back */
    incq          %rcx
    jmp           .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
