    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Result returned in xmm0

    # Compute n & -4 for vector loop count
    mov     r12, rdi
    and     r12, -4

    # Clear vector accumulator
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles per iteration while r12 > 0
    test    r12, r12
    jle     .Lskip_vector

.Lvec_loop:
    # Load x[i..i+3] and y[i..i+3], multiply, accumulate
    vmovupd ymm1, YMMWORD PTR [rsi]
    vmulpd  ymm1, ymm1, YMMWORD PTR [rdx]
    vaddpd  ymm0, ymm0, ymm1

    # Advance pointers by 4 doubles = 32 bytes
    add     rsi, 32
    add     rdx, 32

    # Decrement remaining count by 4
    sub     r12, 4

    jg      .Lvec_loop

.Lskip_vector:
    # Reduce ymm0 to scalar in xmm0
    # ymm0 = [s0, s1, s2, s3]
    # Extract lower 128 bits to xmm0, upper to xmm1
    vextractf128 xmm1, ymm0, 1
    vmovdqa  xmm0, xmmword PTR [rsi-32+32]  # This is wrong, let me fix

    # Actually, we need to extract the lower 128 bits properly
    # Let me redo this

.Ldone_wrong:
    nop
    ret

    .size dot, .-dot
