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
    vmovupd ymm1, XMMWORD PTR [rsi]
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
    vmovlo   xmm0, ymm0

    # Add upper to lower: xmm0 = [s0+s2, s1+s3]
    vaddpd   xmm0, xmm0, xmm1

    # Horizontal sum of two elements in xmm0
    # xmm0 = [a, b], we want a+b
    vshufpd  xmm1, xmm0, xmm0, 1   # xmm1 = [b, a]
    vaddpd   xmm0, xmm0, xmm1      # xmm0 = [a+b, a+b]

    # Now xmm0 contains the partial sum from vector part
    # Set up scalar loop for remaining elements
    # Remaining count = n - (n & -4)
    mov     rcx, rdi               # rcx = n
    and     rcx, 3                 # rcx = n mod 4

    test    rcx, rcx
    jle     .Ldone

.Lscalar_loop:
    # Load x[i], y[i], multiply, add to xmm0
    vmulsd  xmm1, QWORD PTR [rsi], QWORD PTR [rdx]
    vaddsd  xmm0, xmm0, xmm1

    # Advance pointers by 8 bytes
    add     rsi, 8
    add     rdx, 8

    # Decrement remaining count
    dec     rcx

    jg      .Lscalar_loop

.Ldone:
    # Zero other YMM registers before returning
    vzeroupper

    ret

    .size dot, .-dot
