    .file   "scal.s"
    .globl  scal
    .type   scal, @function
scal:
    # System V ABI:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double *)
    #
    # We will multiply each element x[i] by a.
    #
    # Use SSE2: load scalar a into a vector, then do a loop of:
    #   vmulsd / vmulps? No, we want doubles.
    # Actually, we can load the scalar a into a YMM/XMM register and use
    # vmulpd (broadcast) or just use a scalar multiply in a loop.
    #
    # Better approach for simplicity and correctness: use a loop with
    # scalar SSE2 double multiply. Or use AVX to process 4 doubles at once
    # (ymm holds 4 doubles = 32 bytes = 256 bits).
    #
    # Let's use AVX for throughput when possible, but we need to handle
    # the tail. Since n can be any value >= 1, let's do:
    #   - Process n/4 groups of 4 doubles using AVX (vmulpd with ymm)
    #   - Handle the remaining 0-3 doubles with scalar SSE2
    #
    # But wait: the problem says we may use SSE2, AVX, AVX2. Let's use AVX
    # for the main loop and SSE2 for the remainder.
    #
    # Registers (System V):
    #   rdi = n (original), we'll use rcx as a counter
    #   xmm0 holds 'a' on entry, but we should save it.
    #   rsi = x pointer
    #
    # We need to preserve: rbx, rbp, r12-r15, xmm6-xmm15 (callee-saved)
    # But we'll try to only use caller-saved registers where possible.
    #
    # Let's save xmm0 (which holds 'a') into a callee-saved xmm register,
    # or just use it and be careful. Actually, since 'a' is in xmm0 on entry
    # and we need to use it throughout, let's move it to xmm1 (caller-saved,
    # so we don't need to preserve it beyond the function).
    #
    # Plan:
    #   1. Save 'a' from xmm0 into xmm1
    #   2. Load 'a' into ymm1 using vbroadcastsd (AVX)
    #   3. Set up loop for groups of 4: count = n / 4
    #   4. Main AVX loop: for each iteration, load 4 doubles from x,
    #      multiply by ymm1 (broadcast a), store back
    #   5. Handle remainder: r = n % 4, loop r times with scalar vmulsd
    #
    # But vbroadcastsd is AVX (not SSE2). That's allowed.
    #
    # Alternative simpler approach: just use a scalar loop with SSE2.
    # Given that the problem doesn't specify performance requirements beyond
    # using vector instructions, a simple scalar SSE2 loop is fine and
    # less error-prone. But let's do a reasonable vectorized version.
    #
    # Let me go with:
    #   - Use AVX to process 4 doubles at a time in the main loop
    #   - Use SSE2 scalar for the tail
    #
    # Save/restore what's needed.

    push    rbp
    mov     rbp, rsp
    push    rbx          # save rbx
    push    r12          # save r12

    # rdi = n, rsi = x, xmm0 = a
    mov     r12, rdi     # r12 = n
    mov     rdx, rsi     # rdx = x pointer

    # Save 'a' to memory or a register. Let's put it in xmm1.
    # We'll use ymm1 for the broadcast version.
    vzeroupper

    # Load a into ymm1 via broadcast
    # xmm0 has a. 
    vinsertf128 ymm0, ymm0, xmm0, 0  # ymm0 = [0, 0, 0, a]? No.
    # Actually, let's just do:
    #   movapd  ymm0, [zero] -- no, we don't have zero.
    # Better: 
    #   vmovsd  xmm2, xmm0     # xmm2 = a (low 64 bits)
    #   vzeroupper already done
    #   vinsertf128 ymm1, ymm1, xmm2, 0  -- this puts xmm2 into low 128 of ymm1
    #   But we want all 4 elements to be a. 
    #   vpbroadcastsd ymm1, [mem] -- but we need the value in memory or in xmm.
    #   Actually: vpbroadcastsd ymm, xmm/m64 -- yes!
    #   vpbroadcastsd ymm1, xmm0   # broadcast xmm0's low 64 bits to all 4 dwords? 
    #   Wait, vpbroadcastsd broadcasts a 64-bit element to all 4 64-bit lanes.
    #   Yes: vpbroadcastsd ymm1, xmm0  makes ymm1 = {a, a, a, a}

    vpbroadcastsd ymm1, xmm0   # ymm1 = [a, a, a, a]

    # Now set up the loop.
    # Number of full groups of 4:
    mov     rcx, r12
    shr     rcx, 2       # rcx = n / 4
    # rdx still points to x
    # r12 still has n

    # Main AVX loop
    .Lloop_avx:
    test    rcx, rcx
    jz      .Ltail
    vmulpd  ymm2, ymm1, [rdx]     # ymm2 = a * x[i..i+3]
    vmovapd [rdx], ymm2           # store back
    add     rdx, 32               # 4 doubles * 8 bytes = 32
    dec     rcx
    jne     .Lloop_avx

    # Tail: process remaining (n & 3) elements
.Ltail:
    mov     rcx, r12
    and     rcx, 3               # rcx = n % 4

    # We'll use xmm1 for scalar multiply. But xmm1 has the broadcast value,
    # we just need the low 64 bits which is a. Let's use vmulsd with xmm1.
    # Actually, let's keep 'a' in xmm1 (low 64 bits) for scalar ops.
    # xmm1 low 64 bits = a, that's fine.

.Lloop_tail:
    test    rcx, rcx
    jz      .Ldone
    vmulsd  xmm3, [rdx], xmm1    # xmm3 = a * x[i]
    movsd   [rdx], xmm3          # store back
    add     rdx, 8
    dec     rcx
    jne     .Lloop_tail

.Ldone:
    vzeroupper
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
