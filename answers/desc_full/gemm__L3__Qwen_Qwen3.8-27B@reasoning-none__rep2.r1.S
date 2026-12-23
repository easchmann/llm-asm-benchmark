    .text
    .globl gemm
    .type gemm, @function
    .p2align 4

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8  = A
#   %r9  = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    subq    $32, %rsp

    # Save alpha and beta
    movsd   %xmm0, 24(%rsp)     # alpha
    movsd   %xmm1, 16(%rsp)     # beta

    # Assign to registers
    movq    %rdi, %rbx          # ni -> %rbx
    movq    %rsi, %r12          # nj -> %r12
    movq    %rdx, %r13          # nk -> %r13
    movq    %rcx, %r14          # C  -> %r14
    movq    %r8,  %r15          # A  -> %r15
    movq    %r9,  %r10          # B  -> %r10

    # Load alpha into %xmm3, beta into %xmm4
    movsd   24(%rsp), %xmm3     # alpha
    movsd   16(%rsp), %xmm4     # beta

    # Triple loop: i, j, k
    movq    $0, %rcx            # i

.Li:
    cmpq    %rbx, %rcx
    jge     .Lend

    # j loop
    movq    $0, %rsi            # j

.Lj:
    cmpq    %r12, %rsi
    jge     .Li_next

    # Compute C[i][j] = alpha * sum_k(A[i][k] * B[k][j]) + beta * C[i][j]
    # First, compute beta * C[i][j]
    movq    %rcx, %r11
    imulq   %r12, %r11          # i * nj
    addq    %rsi, %r11          # i * nj + j
    leaq    (%r14, %r11, 8), %r11  # &C[i][j]
    movsd   (%r11), %xmm0
    mulsd   %xmm4, %xmm0        # beta * C[i][j]

    # Dot product: sum = 0
    movsd   $0.0, %xmm1

    # A row i base pointer: &A[i][0]
    movq    %rcx, %r11
    imulq   %r13, %r11          # i * nk
    leaq    (%r15, %r11, 8), %r11  # &A[i][0]

    # k loop
    movq    $0, %rdx            # k

.Lk:
    cmpq    %r13, %rdx
    jge     .Lk_end

    # A[i][k]
    movsd   (%r11, %rdx, 8), %xmm2

    # B[k][j] = B + (k * nj + j)
    movq    %rdx, %r11
    imulq   %r12, %r11          # k * nj
    addq    %rsi, %r11          # k * nj + j
    leaq    (%r10, %r11, 8), %r11  # &B[k][j]
    movsd   (%r11), %xmm5

    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm1

    incq    %rdx
    jmp     .Lk

.Lk_end:
    # xmm1 = sum, xmm0 = beta * C[i][j]
    mulsd   %xmm3, %xmm1        # alpha * sum
    addsd   %xmm0, %xmm1        # result

    # Store to C[i][j]
    movq    %rcx, %r11
    imulq   %r12, %r11          # i * nj
    addq    %rsi, %r11          # i * nj + j
    leaq    (%r14, %r11, 8), %r11  # &C[i][j]
    movsd   %xmm1, (%r11)

    incq    %rsi
    jmp     .Lj

.Li_next:
    incq    %rcx
    jmp     .Li

.Lend:
    addq    $32, %rsp
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
