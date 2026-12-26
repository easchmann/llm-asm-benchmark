    .text
    .globl syrk
    .type syrk, @function
    .p2align 4

# Function: syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Computes: C[i][j] = beta * C[i][j] + alpha * sum_k(A[i][k] * A[j][k]) for j <= i
# C is n x n, A is n x m, both row-major
# System V calling convention:
#   %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp
    movdqa  %xmm6, 0(%rsp)
    movdqa  %xmm7, 16(%rsp)

    # Save arguments
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r12          # r12 = C
    movq    %rcx, %r15          # r15 = A
    movapd  %xmm0, %xmm6        # xmm6 = alpha
    movapd  %xmm1, %xmm7        # xmm7 = beta

    # rax = i (outer loop index)
    xorq    %rax, %rax

.Louter:
    cmpq    %r14, %rax
    jge     .Ldone

    # r10 = &A[i][0]
    movq    %rax, %r10
    imulq   %r13, %r10
    leaq    (%r15, %r10, 8), %r10

    # rcx = j (inner loop index)
    xorq    %rcx, %rcx

.Linner:
    cmpq    %rax, %rcx          # j > i?
    jg      .Lnext_i

    # r11 = &A[j][0]
    movq    %rcx, %r11
    imulq   %r13, %r11
    leaq    (%r15, %r11, 8), %r11

    # Initialize accumulator to zero
    vzeroall

    # Set up pointers for k-loop
    movq    %r10, %r8           # r8 = ptr to A[i][k]
    movq    %r11, %r9           # r9 = ptr to A[j][k]

    # Number of full vector iterations (4 doubles each)
    movq    %r13, %rdx
    shrq    $2, %rdx            # rdx = m / 4

.Lkvec_loop:
    testq   %rdx, %rdx
    jz      .Lkvec_done

    vmovupd (%r8), %ymm1
    vmovupd (%r9), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %r9
    decq    %rdx
    jmp     .Lkvec_loop

.Lkvec_done:
    # Handle tail: remaining = m % 4
    movq    %r13, %rdx
    andq    $3, %rdx

.Lktail_loop:
    testq   %rdx, %rdx
    jz      .Lhsum

    vmovupd (%r8), %xmm1
    vmovupd (%r9), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    decq    %rdx
    jmp     .Lktail_loop

.Lhsum:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vshufpd $0x1, %xmm0, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Compute address of C[i][j]: C + i*n + j (in elements)
    # r14 = n, rax = i, rcx = j
    movq    %rax, %r10
    imulq   %r14, %r10
    leaq    (%r12, %r10, 8), %r10
    leaq    (%r10, %rcx, 8), %r10   # r10 = &C[i][j]

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1     # beta * C[i][j]
    vmulsd  %xmm6, %xmm0, %xmm0     # alpha * dot
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)

    incq    %rcx
    jmp     .Linner

.Lnext_i:
    incq    %rax
    jmp     .Louter

.Ldone:
    movdqa  0(%rsp), %xmm6
    movdqa  16(%rsp), %xmm7
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size syrk, .-syrk
