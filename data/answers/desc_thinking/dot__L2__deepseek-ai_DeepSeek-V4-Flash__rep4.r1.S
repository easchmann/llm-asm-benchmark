.globl dot
.type dot, @function

.text
dot:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Returns: xmm0 = dot product (double)

    # Initialize accumulator to 0
    xorps %xmm0, %xmm0

    # Check if n >= 4
    cmp $4, %rdi
    jl .Lscalar_start

    # Vectorized 4x loop
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rdi, %rax              # copy n
    shr $2, %rax                # n/4 number of vector iterations
    shl $4, %rax                # bytes to step = n/4 * 32 (4 doubles * 8 bytes)
    xor %rcx, %rcx              # i = 0

.Lvec_loop:
    vmovupd (%rsi,%rcx), %ymm1
    vmovupd (%rdx,%rcx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rcx
    cmp %rax, %rcx
    jl .Lvec_loop

    # Sum the 4 lanes of %ymm0 into a single scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Handle remainder (n % 4)
    mov %rdi, %rax
    and $3, %rax                # n % 4
    jz .Ldone                   # if remainder is 0, done

    # Get the start index for scalar tail: count of vector elements
    mov %rdi, %rcx
    and $-4, %rcx               # round down to multiple of 4
    cmp %rdi, %rcx
    jge .Ldone                  # if no elements left

.Lscalar_tail:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_tail
    jmp .Ldone

# Scalar path for n < 4
.Lscalar_start:
    xor %rcx, %rcx
.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd (%rdx,%rcx,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop

.Ldone:
    ret
.size dot, .-dot
