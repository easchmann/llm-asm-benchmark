    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI:
#   Integer/pointer args (in order): RDI, RSI, RDX, RCX, R8, R9, R10, R11
#   SSE args (in order): XMM0, XMM1, ...
#
# Argument mapping:
#   1. long ni           -> RDI
#   2. long nj           -> RSI
#   3. long nk           -> RDX
#   4. double alpha      -> XMM0
#   5. double beta       -> XMM1
#   6. double *C         -> RCX  (6th int/ptr arg)
#   7. const double *A   -> R8   (7th int/ptr arg)
#   8. const double *B   -> R9   (8th int/ptr arg)

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Allocate space for alpha, beta, and temporaries
    subq    $128, %rsp

    # Save alpha and beta on the stack
    # Use fixed offsets from rsp (rsp is now stable)
    movapd  %xmm0, 16(%rsp)    # save alpha at offset 16
    movapd  %xmm1, 8(%rsp)     # save beta at offset 8

    # Assign to callee-saved registers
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

    # For this row i:
    # C_row = C + i * nj
    # A_row = A + i * nk

    # Compute i * nj
    movq    %r14, %rcx
    imulq   %rax, %rcx              # rcx = i * nj
    leaq    (%r12, %rcx, 8), %r8    # r8 = &C[i][0]

    # Compute i * nk
    movq    %r13, %rcx
    imulq   %rax, %rcx              # rcx = i * nk
    leaq    (%r11, %rcx, 8), %r9    # r9 = &A[i][0]

    # First: scale C[i][j] by beta for all j
    xorq    %rbx, %rbx              # rbx = j = 0
.L_beta_loop:
    cmpq    %rbx, %r14
    jge     .L_beta_done
    # C[i][j] = beta * C[i][j]
    movsd   (%r8, %rbx, 8), %xmm2   # C[i][j]
    mulsd   8(%rsp), %xmm2          # beta * C[i][j]
    movsd   %xmm2, (%r8, %rbx, 8)   # C[i][j] = result
    incq    %rbx
    jmp     .L_beta_loop
.L_beta_done:

    # Now k loop: for k = 0 to nk-1
    xorq    %rdx, %rdx              # rdx = k = 0
.L_k_loop:
    cmpq    %rdx, %r13
    jge     .L_k_done

    # Load A[i][k]: A_row + k
    movsd   (%r9, %rdx, 8), %xmm3   # xmm3 = A[i][k]

    # Precompute B_row base: B + k * nj
    movq    %r14, %rcx
    imulq   %rdx, %rcx              # rcx = k * nj
    leaq    (%r10, %rcx, 8), %r11   # r11 = &B[k][0]

    # j loop: for j = 0 to nj-1
    xorq    %rbx, %rbx              # rbx = j = 0
.L_j_loop:
    cmpq    %rbx, %r14
    jge     .L_j_done

    # Load B[k][j]
    movsd   (%r11, %rbx, 8), %xmm4  # xmm4 = B[k][j]

    # Compute alpha * A[i][k] * B[k][j]
    mulsd   %xmm4, %xmm3            # xmm3 = A[i][k] * B[k][j]
    mulsd   16(%rsp), %xmm3         # xmm3 = alpha * A[i][k] * B[k][j]

    # C[i][j] += xmm3
    movsd   (%r8, %rbx, 8), %xmm5   # load C[i][j]
    addsd   %xmm3, %xmm5            # xmm5 = C[i][j] + result
    movsd   %xmm5, (%r8, %rbx, 8)   # store back

    incq    %rbx
    jmp     .L_j_loop
.L_j_done:

    incq    %rdx
    jmp     .L_k_loop
.L_k_done:

    incq    %rax
    jmp     .L_outer_i

.L_done_i:
    # Restore stack
    addq    $128, %rsp

    # Restore callee-saved registers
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
