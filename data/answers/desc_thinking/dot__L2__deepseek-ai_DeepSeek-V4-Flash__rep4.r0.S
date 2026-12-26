/* dot.S - dot product implementation in x86-64 AT&T syntax */
.globl dot
.type dot, @function

.text
dot:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Returns: xmm0 = dot product (double)

    # Since n >= 1, we can use AVX/SSE for at least one element.
    # We'll process in blocks of 4 doubles using AVX2 if possible,
    # fall back to scalar for tail if needed.
    # We have n in rdi (64-bit). Convert to loop counter.

    xorps %xmm0, %xmm0          # accumulator = 0.0

    # Check if n >= 4, and if so, process 4 at a time using AVX2
    cmp $4, %rdi
    jl .Lscalar_loop

    # Vectorized 4x loop
    vxorpd %ymm0, %ymm0, %ymm0  # 4-lane accumulator (upper part will contain 0)
    mov %rdi, %rax              # copy n
    shr $2, %rax                # n / 4 (integer division, floor)
    shl $4, %rax                # bytes to step = n/4 * 16 (4 doubles * 8 bytes each)
    xor %rcx, %rcx              # i = 0

.Lvec_loop:
    vmovupd (%rsi,%rcx), %ymm1  # load 4 doubles from x
    vmovupd (%rdx,%rcx), %ymm2  # load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1  # multiply elementwise
    vaddpd %ymm1, %ymm0, %ymm0  # accumulate into %ymm0
    add $32, %rcx               # advance 4*8=32 bytes
    cmp %rax, %rcx
    jne .Lvec_loop

    # Sum the 4 lanes of %ymm0 into a single scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits -> %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # add low+high
    vpermilpd $0b01, %xmm0, %xmm1  # swap the two doubles in xmm0
    vaddpd %xmm1, %xmm0, %xmm0     # sum of two doubles

    # Now %xmm0 has the sum of the 4-vector groups.
    # Handle remainder (n % 4) with scalar code.

    mov %rdi, %rax
    and $3, %rax                 # n % 4
    cmp $0, %rax
    je .Ldone

    # Scalar tail: process remaining elements
    mov %rdi, %rcx
    and $-4, %rcx               # rounds down to multiple of 4 -> start index
    # rcx = number of elements processed so far

.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1  # load x[i]
    mulsd (%rdx,%rcx,8), %xmm1  # x[i] * y[i]
    addsd %xmm1, %xmm0          # accumulate in scalar
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop
    jmp .Ldone

# If fewer than 4 elements, just do scalar from start
.Lscalar_start:
    xor %rcx, %rcx
.Lscalar_loop_only:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop_only

.Ldone:
    ret
.size dot, .-dot
