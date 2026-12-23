# syrk: computes C = beta*C + alpha*A*A^T (lower triangle)
# System V x86-64 calling convention
# Args:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C
#   %rcx = A

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save callee-saved XMM registers we will use
    subq    $32, %rsp
    movdqa  %xmm6, 0(%rsp)
    movdqa  %xmm7, 16(%rsp)

    # Save arguments to callee-saved registers
    movq    %rdi, %r14          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r12          # C
    movq    %rcx, %r15          # A
    movsd   %xmm0, %xmm6        # alpha -> %xmm6 (callee-saved)
    movsd   %xmm1, %xmm7        # beta -> %xmm7 (callee-saved)

    # i = 0
    xorq    %rax, %rax

.Louter:
    cmpq    %r14, %rax          # i >= n?
    jge     .Ldone

    # j = 0
    xorq    %rcx, %rcx

.Linner:
    cmpq    %rax, %rcx          # j > i?
    jg      .Lnext_i

    # Compute base pointers for A[i] and A[j]
    # ptr_Ai = A + i*m*8
    movq    %rax, %r10
    imulq   %r13, %r10
    leaq    (%r15, %r10, 8), %r10   # r10 = &A[i][0]

    # ptr_Aj = A + j*m*8
    movq    %rcx, %r11
    imulq   %r13, %r11
    leaq    (%r15, %r11, 8), %r11   # r11 = &A[j][0]

    # Initialize accumulator
    vzeroall

    # Compute dot product of A[i] and A[j] over k=0..m-1
    movq    %r10, %r8           # ptr_Ai
    movq    %r11, %r9           # ptr_Aj
    movq    %r13, %rdx          # count = m

    # Number of full vector iterations (4 doubles at a time)
    movq    %rdx, %rax
    shrq    $2, %rax            # rax = m / 4

.Lkvec_loop:
    testq   %rax, %rax
    jz      .Lkvec_done

    vmovupd (%r8), %ymm1        # load 4 from A[i][k]
    vmovupd (%r9), %ymm2        # load 4 from A[j][k]
    vmulpd  %ymm2, %ymm1, %ymm3 # ymm3 = A[i] * A[j]
    vaddpd  %ymm3, %ymm0, %ymm0 # accumulate
    addq    $32, %r8            # advance ptr_Ai
    addq    $32, %r9            # advance ptr_Aj
    decq    %rax
    jmp     .Lkvec_loop

.Lkvec_done:
    # Handle tail: remaining = m % 4
    movq    %r13, %rdx
    andq    $3, %rdx            # ddx = m % 4

.Lktail_loop:
    testq   %rdx, %rdx
    jz      .Lhsum

    vmovupd (%r8), %xmm1        # load 1 from A[i][k]
    vmovupd (%r9), %xmm2        # load 1 from A[j][k]
    vmulpd  %xmm2, %xmm1, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    addq    $8, %r8
    addq    $8, %r9
    decq    %rdx
    jmp     .Lktail_loop

.Lhsum:
    # Horizontal sum of %ymm0 to get scalar dot product
    # Move upper 128 bits to %xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add lower and upper halves
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now %xmm0 has 2 doubles: [sum_lo, sum_hi]
    # Add the two halves
    # %xmm1 = [sum_hi, sum_hi] via vmovhpd (128-bit form)
    vmovhpd $0x1, %xmm0, %xmm1  # %xmm1 = [sum_hi, sum_hi]
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now %xmm0[0] = total dot product

    # C[i][j] = beta * C[i][j] + alpha * dot
    # Address of C[i][j]: C + i*n*8 + j*8
    movq    %rax, %r10
    imulq   %r14, %r10
    leaq    (%r12, %r10, 8), %r10
    leaq    (%r10, %rcx, 8), %r10   # r10 = &C[i][j]

    vmovsd  (%r10), %xmm1            # load C[i][j]
    vmulsd  %xmm7, %xmm1, %xmm1      # beta * C[i][j]
    vmulsd  %xmm6, %xmm0, %xmm0      # alpha * dot
    vaddsd  %xmm0, %xmm1, %xmm1      # beta*C + alpha*dot
    vmovsd  %xmm1, (%r10)            # store back

    # j++
    incq    %rcx
    jmp     .Linner

.Lnext_i:
    incq    %rax
    jmp     .Louter

.Ldone:
    # Restore callee-saved XMM registers
    movdqa  0(%rsp), %xmm6
    movdqa  16(%rsp), %xmm7
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size syrk, .-syrk
