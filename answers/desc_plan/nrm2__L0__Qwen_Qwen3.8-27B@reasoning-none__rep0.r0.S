    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    mov     rax, rdi          # rax = n (remaining count)
    # rsi = x pointer (already set)

    # Zero the accumulator (ymm0)
    vmovapd ymm0, [rip + .LC0]

    # If n < 4, skip the main vector loop
    cmp     rax, 4
    jb      .Ltail

.Lmain_loop:
    # Load 4 doubles (32 bytes) from rsi
    vmovapd ymm1, [rsi]
    # Square
    vmulpd  ymm2, ymm1, ymm1
    # Accumulate
    vaddpd  ymm0, ymm0, ymm2
    # Advance
    add     rsi, 32
    sub     rax, 4
    cmp     rax, 4
    jae     .Lmain_loop

.Ltail:
    # Process remaining 0-3 elements with scalar SSE
    # Zero a separate xmm accumulator for tail
    vmovsd  xmm0, [rip + .LC0]   # zero lower 64 bits; upper bits of xmm0 don't matter
    # Actually, let's use a dedicated approach: use xmm0 for tail sum
    # But we need to be careful: we want to add tail sum to ymm0's low double.

    # Let me reconsider: use xmm1 for tail accumulator to avoid clobbering issues
    # Initialize tail accumulator
    xorpd   xmm1, xmm1          # xmm1 = 0.0

    # rax = number of remaining elements (0 to 3)
    test    rax, rax
    jz      .Ldone_tail

.Ltail_loop:
    # Load one double
    movsd   xmm2, [rsi]
    # Square
    vmulsd  xmm3, xmm2, xmm2
    # Add to tail accumulator
    vaddsd  xmm1, xmm1, xmm3
    # Advance
    add     rsi, 8
    dec     rax
    test    rax, rax
    jnz     .Ltail_loop

.Ldone_tail:
    # Add tail sum (xmm1) to the low 64 bits of ymm0
    vaddsd  ymm0, ymm0, xmm1

    # Compute square root of the low 64 bits of ymm0
    vsqrtsd ymm0, ymm0, ymm0

    # Result is in the low 64 bits of ymm0, which is xmm0
    ret

.LC0:
    .value 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0
