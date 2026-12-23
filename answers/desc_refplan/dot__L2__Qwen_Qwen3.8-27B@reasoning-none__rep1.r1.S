    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    # Save n in rcx
    mov     rcx, rdi          # rcx = n

    # Compute n_aligned = n & ~3 (largest multiple of 4 <= n)
    # Use a temp register for this
    mov     rax, rdi          # rax = n
    and     rax, -4           # rax = n & -4

    # Check if we have at least 4 elements
    test    rax, rax
    jz      scalar_only       # if n < 4, skip vector part

    # Vector part: process 4 doubles at a time
    vpxor   ymm0, ymm0, ymm0  # zero ymm0

    # Number of vector iterations = (n & -4) / 4
    shr     rax, 2            # rax = number of 4-element groups

vector_loop:
    test    rax, rax
    je      vector_done

    # Load and multiply 4 doubles from x and y
    vmulpd  ymm1, ymm0, [rsi]       # placeholder, will fix
    # Actually: load x[i..i+3] and y[i..i+3], multiply, add to accumulator
    vmulpd  ymm1, [rsi], 32         # ymm1 = x[i..i+3]
    vmulpd  ymm1, ymm1, [rdx], 32   # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  ymm0, ymm0, ymm1        # ymm0 += ymm1

    dec     rax
    jmp     vector_loop

vector_done:
    # Reduce ymm0 to scalar sum in xmm0
    # ymm0 has 4 doubles: [s0, s1] in low 128 bits, [s2, s3] in high 128 bits
    vextractf128 xmm1, ymm0, 1   # xmm1 = high 128 bits = [s2, s3]
    vaddpd   xmm0, xmm0, xmm1    # xmm0 = [s0+s2, s1+s3]

    # Now add the two lanes in xmm0
    # Use a shuffle or extract
    movhlps  xmm1, xmm0          # xmm1 = [s1+s3, s1+s3]
    vaddsd   xmm0, xmm0, xmm1    # xmm0 = (s0+s2) + (s1+s3)

    # Now handle remaining scalar elements: n % 4
    mov     rcx, rdi            # rcx = n
    and     rcx, 3              # rcx = n % 4
    test    rcx, rcx
    je      finish

    # rsi and rdx now point to the start of remaining elements
scalar_loop:
    test    rcx, rcx
    je      finish

    vmulsd  xmm1, [rsi], 8
    vmulsd  xmm1, xmm1, [rdx], 8
    vaddsd  xmm0, xmm0, xmm1

    dec     rcx
    jmp     scalar_loop

finish:
    vzeroupper
    ret

scalar_only:
    # n < 4, so just do scalar loop
    vpxor   xmm0, xmm0, xmm0    # zero xmm0
    mov     rcx, rdi            # rcx = n

scalar_loop2:
    test    rcx, rcx
    je      finish2

    vmulsd  xmm1, [rsi], 8
    vmulsd  xmm1, xmm1, [rdx], 8
    vaddsd  xmm0, xmm0, xmm1

    dec     rcx
    jmp     scalar_loop2

finish2:
    vzeroupper
    ret

    .size dot, .-dot
