    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI argument mapping:
#   1. long ni           -> RDI
#   2. long nj           -> RSI
#   3. long nk           -> RDX
#   4. double alpha      -> XMM0
#   5. double beta       -> XMM1
#   6. double *C         -> RCX  (6th int/ptr arg)
#   7. const double *A   -> R8   (7th int/ptr arg)
#   8. const double *B   -> R9   (8th int/ptr arg)

gemm:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbx

    # Allocate stack space for alpha and beta (16 bytes each, aligned)
    # Total: 32 bytes. We'll use offset 0 for beta and 16 for alpha.
    subq    $32, %rsp

    # Save alpha and beta on the stack
    # rsp is now at the bottom of our allocation
    movapd  %xmm1, (%rsp)          # save beta at rsp
    movapd  %xmm0, 16(%rsp)        # save alpha at rsp+16

    # Assign parameters to callee-saved / temp registers
    movq    %rdi, %r15      # r15 = ni
    movq    %rsi, %r14      # r14 = nj
    movq    %rdx, %r13      # r13 = nk
    movq    %rcx, %r12      # r12 = C
    movq    %r8, %r11       # r11 = A
    movq    %r9, %r10       # r10 = B

    # Main loop: for i = 0 to ni-1
    xorq    %rax, %rax              # rax = i = 0

.L_outer_i:
    cmpq    %rax, %r15
    jge     .L_done_i               # if i >= ni, done

    # Compute pointer to row i of C: &C[i* nj + 0]
    movq    %r14, %rcx
    imulq   %rax, %rcx              # rcx = i * nj
    leaq    (%r12, %rcx, 8), %rbx   # rbx = &C[i][0]

    # Compute pointer to row i of A: &A[i* nk + 0]
    movq    %r13, %rcx
    imulq   %rax, %rcx              # rcx = i * nk
    leaq    (%r11, %rcx, 8), %r8    # r8 = &A[i][0]

    # Step 1: Scale C[i][j] by beta for all j
    xorq    %rcx, %rcx              # rcx = j = 0
.L_beta_loop:
    cmpq    %rcx, %r14
    jge     .L_beta_done
    movsd   (%rbx, %rcx, 8), %xmm2  # C[i][j]
    mulsd   (%rsp), %xmm2           # xmm2 = beta * C[i][j]
    movsd   %xmm2, (%rbx, %rcx, 8)  # store back
    incq    %rcx
    jmp     .L_beta_loop
.L_beta_done:

    # Step 2: k loop
    xorq    %rdx, %rdx              # rdx = k = 0
.L_k_loop:
    cmpq    %rdx, %r13
    jge     .L_k_done

    # Load A[i][k]
    movsd   (%r8, %rdx, 8), %xmm3   # xmm3 = A[i][k]

    # Precompute base pointer for row k of B: &B[k* nj + 0]
    movq    %r14, %rcx
    imulq   %rdx, %rcx              # rcx = k * nj
    leaq    (%r10, %rcx, 8), %r9    # r9 = &B[k][0]

    # j loop: for j = 0 to nj-1
    xorq    %rcx, %rcx              # rcx = j = 0
.L_j_loop:
    cmpq    %rcx, %r14
    jge     .L_j_done

    # Load B[k][j]
    movsd   (%r9, %rcx, 8), %xmm4   # xmm4 = B[k][j]

    # Compute term = alpha * A[i][k] * B[k][j]
    mulsd   %xmm4, %xmm3            # xmm3 = A[i][k] * B[k][j]
    mulsd   16(%rsp), %xmm3         # xmm3 = alpha * A[i][k] * B[k][j]

    # C[i][j] += term
    movsd   (%rbx, %rcx, 8), %xmm5  # load C[i][j]
    addsd   %xmm3, %xmm5            # xmm5 = C[i][j] + term
    movsd   %xmm5, (%rbx, %rcx, 8)  # store back

    incq    %rcx
    jmp     .L_j_loop
.L_j_done:

    incq    %rdx
    jmp     .L_k_loop
.L_k_done:

    incq    %rax
    jmp     .L_outer_i

.L_done_i:
    # Epilogue: restore stack
    addq    $32, %rsp

    # Restore callee-saved registers
    popq    %rbx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp

    ret

    .size gemm, .-gemm
