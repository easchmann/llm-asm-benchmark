#include <stddef.h>

.text
.globl gesummv
.type gesummv, @function

gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp            # n
    movq    %rsi, %rbx            # A
    movq    %rdx, %r12            # B
    movq    %rcx, %r13            # tmp
    movq    %r8,  %r14            # x
    movq    %r9,  %r15            # y

    vmovsd  %xmm0, -8(%rsp)       # alpha
    vmovsd  %xmm1, -16(%rsp)      # beta
    vmovsd  -8(%rsp), %xmm6       # alpha (xmm6)
    vmovsd  -16(%rsp), %xmm7      # beta (xmm7)

    testq   %rbp, %rbp
    jle     .Lend

    xorq    %rax, %rax            # i = 0

.Louter:
    vxorpd  %xmm0, %xmm0, %xmm0   # tmp[i] = 0
    vxorpd  %xmm1, %xmm1, %xmm1   # y[i]  = 0
    vmovsd  %xmm0, (%r13,%rax,8)  # store tmp[i] = 0 (optional)
    vmovsd  %xmm1, (%r15,%rax,8)  # store y[i] = 0 (optional)

    leaq    (%rbx,%rax,8), %rsi   # A + i*n*8 (will add j*8 inside)
    leaq    (%r12,%rax,8), %rdx   # B + i*n*8
    xorq    %rcx, %rcx            # j = 0

.Linner:
    # A[i*n + j]
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmovsd  (%r14,%rcx,8), %xmm3  # x[j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0   # tmp[i] += A[i][j]*x[j]

    # B[i*n + j]
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1   # y[i] += B[i][j]*x[j]

    incq    %rcx
    cmpq    %rbp, %rcx
    jne     .Linner

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)  # y[i]

    incq    %rax
    cmpq    %rbp, %rax
    jne     .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
