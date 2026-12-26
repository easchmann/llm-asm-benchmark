    .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n
    movq    %rdi, %r12
    # r13 = x pointer
    movq    %rsi, %r13
    # r14 = y pointer
    movq    %rdx, %r14

    # Compute q = n / 4, r = n % 4
    movq    %r12, %rax
    shrq    $2, %rax          # rax = n / 4
    andq    $3, %r12          # r12 = n % 4

    # Vector accumulator in ymm1
    vpxor   %ymm1, %ymm1, %ymm1

    # Scalar tail accumulator in xmm3
    vpxor   %xmm3, %xmm3, %xmm3

    # If there are vector chunks, process them
    testq   %rax, %rax
    je      .Ltail_start

.Lvec_loop:
    # Load 4 doubles from x and y (unaligned)
    vmovupd (%r13), %ymm0
    vmovupd (%r14), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm0    # ymm0 = ymm0 * ymm2
    vaddpd  %ymm0, %ymm1, %ymm1    # ymm1 += ymm0
    addq    $32, %r13
    addq    $32, %r14
    decq    %rax
    jnz     .Lvec_loop

    # Reduce ymm1 to a scalar and add to xmm3 (which holds scalar tail sum so far, initially 0)
    # ymm1 = [a, b, c, d]
    # Low 128 bits: [a, b] in xmm1
    # High 128 bits: [c, d] in xmm2
    vmovdqu   %xmm1, %xmm1
    vextractf128 $1, %ymm1, %xmm2
    # xmm1 = [a, b], xmm2 = [c, d]
    vaddpd    %xmm1, %xmm2, %xmm2   # xmm2 = [a+c, b+d]
    # Now add the two doubles in xmm2
    # Use vpshufd to duplicate? Simpler: use vunpckhpd to get [b+d, b+d]
    # Then add to (a+c)
    vunpckhpd %xmm2, %xmm2, %xmm4
    # xmm4 = [b+d, b+d]
    vaddsd    %xmm2, %xmm4, %xmm3   # xmm3 = (a+c) + (b+d) + (tail sum so far)
    # Wait, xmm3 was 0 initially, so now xmm3 = full vector sum
    # But if we go to tail, we need to keep accumulating into xmm3
    # Actually, let's just add the vector sum to xmm3

    # Actually, the above overwrites xmm3. Let me restructure:
    # Let's just compute the scalar sum of ymm1 and add to xmm3.
    # I'll use a cleaner approach: reduce ymm1 to a scalar in xmm4, then add to xmm3.

    # But I already did the reduction. Let me fix the logic.

.Ltail_start:
    # r12 = remaining elements (n % 4), r13 = x ptr, r14 = y ptr
    # xmm3 = current accumulated sum (vector sum if vec loop ran, else 0)

    testq   %r12, %r12
    je      .Ldone

.Lscalar_loop:
    vmovsd  (%r13), %xmm4
    vmovsd  (%r14), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .Lscalar_loop

.Ldone:
    # Result is in xmm3. Move to xmm0 for return.
    vmovsd  %xmm3, %xmm0
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size dot, .-dot
