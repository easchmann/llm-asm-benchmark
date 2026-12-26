    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Result returned in xmm0

    # Save original n in rcx for scalar loop
    mov     rcx, rdi

    # Compute n & -4 for vector loop count
    mov     rax, rdi
    and     rax, -4

    # Clear vector accumulator
    vpxor   ymm0, ymm0, ymm0

    # Advance pointers past the vector portion for scalar loop
    # We'll handle this after the vector loop

    # Vector loop: process 4 doubles per iteration while rax > 0
    test    rax, rax
    jle     .Lskip_vector

.Lvec_loop:
    # Load x[i..i+3] and y[i..i+3], multiply, accumulate
    vmovupd ymm1, ymmword ptr [rsi]
    vmulpd  ymm1, ymm1, ymmword ptr [rdx]
    vaddpd  ymm0, ymm0, ymm1

    # Advance pointers by 4 doubles = 32 bytes
    add     rsi, 32
    add     rdx, 32

    # Decrement remaining count by 4
    sub     rax, 4

    jg      .Lvec_loop

.Lskip_vector:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 xmm1, ymm0, 1
    vmovapd  xmm0, xmm0  # placeholder, we need to get lower 128 bits
    # Actually, extract lower 128 bits
    vextractf128 xmm0, ymm0, 0
    vaddpd   xmm0, xmm0, xmm1

    # Now add the two remaining lanes (low 64 bits + high 64 bits of xmm0)
    vmovhlps xmm1, xmm0, xmm0
    vmovapd  xmm1, xmm1  # high part is in xmm1
    vaddpd   xmm0, xmm0, xmm1

    # Scalar part: process remaining elements
    # rcx is original n, rsi/rdx point past vector portion
    # Number of remaining = original_n - (original_n & -4)
    # But we've already advanced rsi/rdx, so just use the difference
    # Actually, let's compute remaining count
    # The number of elements processed by vector = rax_original & -4
    # Remaining = n - (n & -4) = n & 3
    # But we lost original rax. Let me recompute.
    # Actually, rax was decremented to 0 or negative. Let's use rcx (original n)
    # and compute how many we did.
    # Vector did (original_n & -4) elements. So remaining = rcx - (rcx & -4) = rcx & 3
    # But wait, if n < 4, vector did 0, remaining = n
    # Let's just use: remaining = rcx & 3 won't work if n >= 4
    # Better: we know rsi and rdx have been advanced by 32 * k where k = (n&-4)/4
    # The scalar loop should go from current rsi/rdx for (rcx - vector_count) elements
    # vector_count = (rcx & -4)
    mov     r11d, ecx
    and     r11d, 3
    # If n >= 4, vector processed (n&-4), remaining = n & 3
    # If n < 4, vector processed 0, remaining = n
    # So remaining = n & 3 always works? No: if n=5, n&3=1, correct (4 vector, 1 scalar)
    # if n=3, n&3=3, correct (0 vector, 3 scalar)
    # if n=8, n&3=0, correct (8 vector, 0 scalar)
    # Yes! remaining = n & 3

    test    r11d, r11d
    jle     .Lend_scalar

.Lscalar_loop:
    vmulsd  xmm1, qword ptr [rsi], qword ptr [rdx]
    vaddsd  xmm0, xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     r11d
    jnz     .Lscalar_loop

.Lend_scalar:
    vzeroupper
    ret

    .size dot, .-dot
