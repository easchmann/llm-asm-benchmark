/* axpy: y = a*x + y */
.globl axpy
.type axpy, @function

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    # We must preserve rbx, rbp, r12-r15, and xmm6-xmm15

    # Save callee-saved registers we will use
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $8, %rsp          # align stack to 16 bytes (already aligned? after pushes: 8 pushes = 64, +8 = 72 -> not 16, so subtract 8)

    # Move args to callee-saved regs
    movq   %rdi, %rbp        # n
    movq   %rsi, %rbx        # x
    movq   %rdx, %r12        # y
    movsd  %xmm0, %xmm6      # a (we will keep in xmm6, but xmm6 is callee-saved -> we'll save it later? Actually xmm6-15 are callee-saved, we must save them if we use. We will save all we use.)

    # Save xmm6 because we use it (callee-saved)
    # But we are at the top, we can save it on stack.
    # We already did subq $8, so we can store there.
    movsd  %xmm6, (%rsp)     # save a

    # Try to use AVX (if CPU supports, but we don't check. We can just use AVX instructions, assuming supported. But we can also do SSE2. The problem says we *may* use, not must.
    # We'll use SSE2 for simplicity, but we can use AVX for wider.

    # Check if we can use 256-bit? We don't know alignment. We'll handle.

    # Let's do a simple loop, process 4 doubles at a time using SSE2 (128-bit) or 8 with AVX2.
    # We'll use AVX2 for 256-bit.

    # x and y may be unaligned? We'll use unaligned loads/stores.

    # We need to process n elements. n >= 1.

    # Let's copy n to r13, and compute number of 8-element chunks.
    movq   %rbp, %r13       # n

    # No need for zeroing? We'll handle tail.

    # AVX2 path: if we have at least 8 elements, we can do 256-bit.
    cmpq   $8, %r13
    jb     .Ltail

    # Process 8 elements per iteration (AVX2)
    # We need to broadcast a into all 4 doubles (ymm). We'll use vbroadcastsd or vinsertf128.
    # Since we have a in xmm6 (saved), we can broadcast to ymm0.
    # But we saved a in memory. Let's load it back.
    movsd  (%rsp), %xmm7     # a
    vbroadcastsd %xmm7, %ymm0   # ymm0 = a,a,a,a (but each 128-bit lane has 2 doubles? Actually vbroadcastsd from xmm repeats across 256-bit: bits 0-63, 64-127 same, 128-191 same, 192-255 same -> 4 copies)

    # Initialize loop counter: r14 = 0 (index)
    xorl   %r14d, %r14d

    # Number of 8-element chunks: r15 = n / 8
    movq   %r13, %r15
    shrq   $3, %r15         # r15 = n/8

    .Lloop8:
        # Load x[i..i+7] (256-bit)
        vmovupd (%rbx,%r14,8), %ymm1   # x + 8*r14
        vmovupd (%r12,%r14,8), %ymm2   # y
        vfmadd231pd %ymm0, %ymm1, %ymm2  # ymm2 = a*x + y (FMA, but we may use vmulpd+vaddpd for simplicity)
        # Let's use vmulpd + vaddpd to be safe (FMA may not be available? AVX2 doesn't guarantee FMA? FMA3 is separate. Use vmulpd and vaddpd)
        # Actually AVX2 includes FMA? No, FMA is separate. So we do:
        # vmulpd %ymm0, %ymm1, %ymm3
        # vaddpd %ymm2, %ymm3, %ymm2
        # We'll do that.
        vmulpd  %ymm0, %ymm1, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm2
        vmovupd %ymm2, (%r12,%r14,8)

        # increment index by 8
        addq    $8, %r14
        decq    %r15
        jnz     .Lloop8

    # Tail: remaining elements = n % 8
    movq   %r13, %r15
    andq   $7, %r15         # r15 = n % 8
    # If zero, done.
    testq  %r15, %r15
    jz     .Ldone

    # Process scalar for tail
.Ltail:
    # r15 = number of tail elements (used as counter)
    # r14 already contains index for start of tail if we came from loop, but if we jumped directly from cmp, r14=0.
    # At start, r14=0, r15 = n (since n < 8). So we can loop.

    # Load a from memory to xmm6 (we saved it)
    movsd  (%rsp), %xmm6    # a
    # We'll use SSE2 scalar.

.Ltail_loop:
    testq  %r15, %r15
    jz     .Ldone
    movsd  (%rbx,%r14,8), %xmm1   # x[i]
    movsd  (%r12,%r14,8), %xmm2   # y[i]
    mulsd  %xmm6, %xmm1          # a*x[i]
    addsd  %xmm2, %xmm1          # a*x[i] + y[i]
    movsd  %xmm1, (%r12,%r14,8)
    incq   %r14
    decq   %r15
    jmp    .Ltail_loop

.Ldone:
    # Restore stack
    addq   $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

.size axpy, .-axpy
