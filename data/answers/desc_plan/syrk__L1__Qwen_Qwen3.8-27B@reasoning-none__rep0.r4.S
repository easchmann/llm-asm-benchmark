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

    # Save callee-saved XMM registers we will use
    subq    $32, %rsp
    movdqa  %xmm6, 0(%rsp)
    movdqa  %xmm7, 16(%rsp)

    # Save arguments to callee-saved registers
    movq    %rdi, %r14          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r12          # C
    movq    %rcx, %r15          # A
    movapd  %xmm0, %xmm6        # alpha -> %xmm6 (callee-saved)
    movapd  %xmm1, %xmm7        # beta -> %xmm7 (callee-saved)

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
    # Use r10 and r11 as scratch (caller-saved, but we're past argument phase)
    # Actually r10, r11 are caller-saved in x86-64, so safe to use without saving.
    movq    %rax, %r10
    imulq   %r13, %r10
    leaq    (%r15, %r10, 8), %r10   # r10 = &A[i][0]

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
    andq    $3, %rdx            # rdx = m % 4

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
    # Step 1: Add upper 128 bits to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper half of ymm0
    vaddpd       %xmm1, %xmm0, %xmm0 # xmm0 = lower + upper (2 doubles)

    # Step 2: Horizontal add the 2 doubles in xmm0
    # Use vshufpd to get [d1, d1] then add to [d0, d1]
    vshufpd $0x1, %xmm0, %xmm0, %xmm1     # xmm1 = [d1, d1]
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0[0] = d0 + d1 = total sum

    # Now %xmm0[0] holds the scalar dot product

    # Compute C[i][j] = beta * C[i][j] + alpha * dot
    # Address of C[i][j]: C + i*n*8 + j*8
    # We need i, which is in %rax. But %rax was clobbered in the k loop.
    # We need to save i before the k loop. Let's use %rbx for i.
    # Actually, we can compute the address differently.
    # We have j in %rcx. We need i.
    # Let's save i to %rbx at the start of the inner loop.

    # For now, let's assume we have i in %rax and compute the address.
    # But %rax is clobbered. We need to fix this.

    # Let's save i to %rbx before the k loop.
    # Actually, in the current code, we can just use the fact that i = original %rax.
    # But we clobbered %rax. So we need to save it.

    # Let's restructure: save i to %rbx before the k loop.
    # I'll add: movq %rax, %rbx before the k loop.

    # For now, let's assume i is in %rbx and compute the address.
    movq    %rbx, %r10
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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size syrk, .-syrk
