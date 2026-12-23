    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta,
    #              const double *A, const double *B,
    #              double *tmp, const double *x, double *y)
    #
    # Entry (System V AMD64):
    #   rdi  = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi  = A
    #   rdx  = B
    #   rcx  = tmp
    #   r8   = x
    #   r9   = y

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $32, %rsp          # 64 bytes of stack for alpha/beta (8-aligned)

    # Save arguments
    movq    %rdi, %r12  # n
    movq    %rsi, %r13  # A
    movq    %rdx, %r14  # B
    movq    %rcx, %r15  # tmp
    movq    %r8,  %r10  # x
    movq    %r9,  %r11  # y

    # Save alpha, beta to stack
    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta

    cmpq    $0, %r12
    jle     .Ldone

    xorq    %rcx, %rcx        # i = 0

.Louter:
    cmpq    %r12, %rcx
    je      .Ldone

    # Load alpha, beta
    movsd   -8(%rbp), %xmm0   # alpha
    movsd   -16(%rbp), %xmm1  # beta

    # Compute row_start = i * n
    movq    %r12, %rax
    imulq   %rcx, %rax        # rax = i * n
    movq    %rax, %r8         # save row_start in r8

    # Zero accumulators
    xorpd   %xmm2, %xmm2      # tmp_acc
    xorpd   %xmm3, %xmm3      # y_acc

    xorq    %rax, %rax        # j = 0

.Linner:
    cmpq    %r12, %rax
    je      .Lendinner

    # offset = (i*n + j) * 8
    movq    %r8, %rdx         # rdx = i*n
    addq    %rax, %rdx        # rdx = i*n + j
    shlq    $3, %rdx          # rdx = (i*n+j)*8

    # Load A[i*n+j]
    leaq    (%r13, %rdx), %rsi
    movsd   (%rsi), %xmm4

    # Load x[j]
    movq    %rax, %rdx
    shlq    $3, %rdx          # j*8
    leaq    (%r10, %rdx), %rsi
    movsd   (%rsi), %xmm5

    # tmp_acc += A[i*n+j] * x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    # Load B[i*n+j]
    # Recompute offset for B (rdx was modified)
    movq    %r8, %rdx
    addq    %rax, %rdx
    shlq    $3, %rdx
    leaq    (%r14, %rdx), %rsi
    movsd   (%rsi), %xmm4

    # y_acc += B[i*n+j] * x[j]
    # x[j] is still in xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    # j++
    addq    $1, %rax
    jmp     .Linner

.Lendinner:
    # Store tmp[i]
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%r15, %rax), %rdx
    movsd   %xmm2, (%rdx)

    # y[i] = alpha * tmp[i] + beta * y_acc
    # xmm0 = alpha, xmm1 = beta, xmm2 = tmp[i], xmm3 = y_acc
    movsd   %xmm2, %xmm6
    mulsd   %xmm0, %xmm6      # alpha * tmp[i]
    mulsd   %xmm1, %xmm3      # beta * y_acc
    addsd   %xmm6, %xmm3      # result

    # Store y[i]
    movq    %rcx, %rax
    shlq    $3, %rax
    leaq    (%r11, %rax), %rdx
    movsd   %xmm3, (%rdx)

    # i++
    addq    $1, %rcx
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
