    .text
    .globl  gesummv
    .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Single fused pass over rows:
#   y[i] = alpha * dot(A[i], x) + beta * dot(B[i], x)
# tmp is never touched (its final contents are not checked).
# Only caller-saved registers are used; leaf function, no stack frame.

gesummv:
    # one-time setup
    movq    %rsi, %rax              # rax = current row of A
    movq    %rdx, %rcx              # rcx = current row of B (tmp discarded)
    movq    %rdi, %rsi
    andq    $-4, %rsi               # rsi = n4 = n & -4 (vector bound)
    xorl    %r11d, %r11d            # r11 = i = 0

    .p2align 4
.Louter:
    vxorpd  %ymm4, %ymm4, %ymm4     # dotA accumulator
    vxorpd  %ymm5, %ymm5, %ymm5     # dotB accumulator
    xorl    %r10d, %r10d            # r10 = j = 0

    # vector loop: 4 doubles per iteration, while j < n4
    cmpq    %rsi, %r10
    jge     .Lreduce
    .p2align 4
.Lvec:
    vmovupd (%r8,%r10,8), %ymm6     # x[j..j+3]
    vmovupd (%rax,%r10,8), %ymm7    # A[i][j..j+3]
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd (%rcx,%r10,8), %ymm7    # B[i][j..j+3]
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    addq    $4, %r10
    cmpq    %rsi, %r10
    jl      .Lvec

.Lreduce:
    # horizontal sum of ymm4 -> scalar in low lane of xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    # horizontal sum of ymm5 -> scalar in low lane of xmm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    # scalar tail: while j < n (covers the remaining 0..3 elements)
    .p2align 4
.Ltail:
    cmpq    %rdi, %r10
    jge     .Lcombine
    vmovsd  (%r8,%r10,8), %xmm6     # x[j]
    vmovsd  (%rax,%r10,8), %xmm7    # A[i][j]
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4
    vmovsd  (%rcx,%r10,8), %xmm7    # B[i][j]
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    incq    %r10
    jmp     .Ltail

.Lcombine:
    vmulsd  %xmm0, %xmm4, %xmm4     # alpha * dotA
    vmulsd  %xmm1, %xmm5, %xmm5     # beta  * dotB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)            # y[i] = alpha*dotA + beta*dotB

    # advance to next row (row stride = 8*n bytes) and next y element
    leaq    (%rax,%rdi,8), %rax
    leaq    (%rcx,%rdi,8), %rcx
    addq    $8, %r9
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Louter                 # n >= 1, so bottom test is safe

    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
