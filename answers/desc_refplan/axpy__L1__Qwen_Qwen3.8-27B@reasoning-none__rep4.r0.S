    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    # rdi = n
    # rsi = x
    # rdx = y
    # xmm0 = a

    # Save n for the scalar loop
    movq    rdi, rcx        # rcx = n (original)

    # Compute vector count: n rounded down to multiple of 4
    # rax = n & -4
    andq    $-4, rdi        # rdi = n rounded down to multiple of 4
    movq    rdi, rax        # rax = end of vector part (in elements)

    # rdi will be used as index for vector loop
    # Actually, let's use a different approach:
    # rdi = n, we need to loop while index < n_vector_count

    # Let me reorganize:
    # rcx = n (total elements)
    # rax = n & -4 (number of elements to process in vector loop, in elements)
    # We'll use rdi as the byte offset or element index

    # Actually, let's keep it simple:
    # Use rdi as element index i
    # Vector loop: while i < (n & -4), i += 4
    # Scalar loop: while i < n, i += 1

    # First, broadcast a into ymm0
    vmovsd  xmm0, ymm0      # broadcast a to all 4 lanes of ymm0

    # Vector loop
    # i starts at 0
    xorl    rdi, rdi        # rdi = 0 (element index)
    testq   rax, rax
    jle     .Lscalar_start  # if rax <= 0, skip vector loop

.Lvector_loop:
    # Load x[i], x[i+1], x[i+2], x[i+3] from rsi + 8*rdi
    vmovup  ymm1, 8(%rsi, %rdi, 8)   # ymm1 = x[i..i+3]
    # y[i..i+3] from rdx + 8*rdi
    vmulpd  ymm1, ymm1, ymm0         # ymm1 = a * x[i..i+3]
    vaddpd  ymm1, ymm1, 8(%rdx, %rdi, 8)  # ymm1 = a*x + y
    vmovup  ymm1, 8(%rdx, %rdi, 8)       # store back to y

    addq    $4, rdi           # i += 4
    cmpq    rax, rdi
    jl      .Lvector_loop     # if rdi < rax, continue

.Lscalar_start:
    # Scalar loop: process remaining elements
    # rdi = current element index (which is n & -4, i.e., start of remainder)
    # Need to process while rdi < n (rcx)
    testq   rcx, rcx
    jle     .Ldone            # if n <= 0, done (but n >= 1 per spec)

.Lscalar_loop:
    # y[i] = y[i] + a * x[i]
    # rsi points to x, rdx points to y
    # Current element at rsi + 8*rdi and rdx + 8*rdi
    vmulsd  xmm0, 8(%rsi, %rdi, 8)   # xmm0 = a * x[i]
    vaddsd  xmm0, 8(%rdx, %rdi, 8)   # xmm0 = a*x[i] + y[i]
    vmovsd  xmm0, 8(%rdx, %rdi, 8)   # store to y[i]

    addq    $1, rdi           # i += 1
    cmpq    rcx, rdi
    jl      .Lscalar_loop     # if rdi < n, continue

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
