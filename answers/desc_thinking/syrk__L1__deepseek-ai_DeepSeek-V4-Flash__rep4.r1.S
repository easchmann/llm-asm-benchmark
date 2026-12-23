    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # Save arguments
    movq    %rdi, 0(%rsp)       # n
    movq    %rsi, 8(%rsp)       # m
    movsd   %xmm0, 16(%rsp)     # alpha
    movsd   %xmm1, 24(%rsp)     # beta
    movq    %rdx, 32(%rsp)      # C
    movq    %rcx, %r15          # A base (callee-saved)

    # Register usage:
    #   rbx = i
    #   r12 = j
    #   r13 = k
    #   r14 = row pointer for C
    #   r15 = A base
    #   rbp = temporary

    xorq    %rbx, %rbx          # i = 0

.Louter_loop:
    cmpq    0(%rsp), %rbx       # while (i < n)
    jge     .Ldone

    # Compute pointer to C[i][0] = C + i*n
    movq    0(%rsp), %rax       # n
    imulq   %rbx, %rax          # i*n
    leaq    (%rdx,%rax,8), %r14 # r14 = C + i*n*8 (but we saved C in 32(%rsp))
    # Actually, C is in 32(%rsp). Let's load it:
    movq    32(%rsp), %rax      # C base
    movq    0(%rsp), %rdx       # n
    imulq   %rbx, %rdx          # i*n
    leaq    (%rax,%rdx,8), %r14 # r14 = &C[i][0]

    xorq    %r12, %r12          # j = 0

.Linner_loop:
    cmpq    %rbx, %r12          # while (j <= i)
    jg      .Linner_done

    # Load beta * C[i][j]
    movsd   0(%r14,%r12,8), %xmm4   # xmm4 = C[i][j]
    mulsd   24(%rsp), %xmm4          # xmm4 *= beta
    movsd   %xmm4, %xmm5             # xmm5 = beta * C[i][j] (accumulator)

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    xorpd   %xmm6, %xmm6        # sum = 0.0
    xorq    %r13, %r13          # k = 0

.Lk_loop:
    cmpq    8(%rsp), %r13       # while (k < m)
    jge     .Lk_done

    # Load A[i][k] = A + i*m + k
    movq    8(%rsp), %rax       # m
    imulq   %rbx, %rax          # i*m
    addq    %r13, %rax          # i*m + k
    movsd   0(%r15,%rax,8), %xmm0   # A[i][k]

    # Load A[j][k] = A + j*m + k
    movq    8(%rsp), %rax       # m
    imulq   %r12, %rax          # j*m
    addq    %r13, %rax          # j*m + k
    movsd   0(%r15,%rax,8), %xmm1   # A[j][k]

    mulsd   %xmm1, %xmm0        # A[i][k] * A[j][k]
    addsd   %xmm0, %xmm6        # sum += product

    incq    %r13
    jmp     .Lk_loop

.Lk_done:
    # Compute alpha * sum + beta * C[i][j]
    mulsd   16(%rsp), %xmm6     # alpha * sum
    addsd   %xmm6, %xmm5        # beta*C + alpha*sum
    movsd   %xmm5, 0(%r14,%r12,8)  # C[i][j] = result

    incq    %r12
    jmp     .Linner_loop

.Linner_done:
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
