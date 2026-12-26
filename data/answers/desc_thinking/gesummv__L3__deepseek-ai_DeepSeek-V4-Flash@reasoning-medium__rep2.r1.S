/* gesummv: y = alpha * A * x + beta * B * x
   n, alpha, beta, A, B, tmp, x, y
   System V AMD64 calling convention.
   Scalar SSE2 implementation.
*/
.globl gesummv
gesummv:
    /* Preserve frame pointer and callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments that survive the outer loop */
    movq    %rdi, %r10          /* n */
    movsd   %xmm0, %xmm14       /* alpha */
    movsd   %xmm1, %xmm15       /* beta */
    movq    %rdx, %r11          /* A */
    movq    %rcx, %r12          /* B */
    movq    %r8,  %r13          /* tmp (unchanged scratch) */
    movq    %r9,  %r14          /* x */
    movq    16(%rbp), %r15      /* y */

    xorq    %rbx, %rbx          /* i = 0 */
    jmp     .Louter_cond

.Louter_loop:
    /* Row pointers: A + i*n, B + i*n */
    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r11,%rax,8), %rdi     /* &A[i*n] */
    leaq    (%r12,%rax,8), %rsi     /* &B[i*n] */

    /* sumA = sumB = 0.0 */
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    /* Inner loop over columns */
    xorl    %ecx, %ecx              /* j = 0 */
    jmp     .Linner_cond

.Linner_loop:
    /* sumA += A[i*n+j] * x[j] */
    movsd   (%rdi,%rcx,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0

    /* sumB += B[i*n+j] * x[j] */
    movsd   (%rsi,%rcx,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incq    %rcx
.Linner_cond:
    cmpq    %r10, %rcx
    jl      .Linner_loop

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd   %xmm14, %xmm0
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)

    incq    %rbx
.Louter_cond:
    cmpq    %r10, %rbx
    jl      .Louter_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
