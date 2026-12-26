.globl dot
.type dot, @function

.text
dot:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Returns: xmm0 = dot product (double)

    xorps %xmm0, %xmm0          # scalar accumulator = 0
    
    cmp $4, %rdi
    jl .Lscalar_start           # if n < 4, use scalar path

    # Vectorized 4x loop
    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    xor %rcx, %rcx              # i = 0
    mov %rdi, %r8
    and $-4, %r8                # r8 = number of elements to process in vectors (n rounded down to multiple of 4)

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rcx
    cmp %r8, %rcx
    jl .Lvec_loop

    # Sum the 4 lanes of %ymm0 into a single scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # Handle remainder (n % 4) - elements from index r8 to n-1
    cmp %r8, %rdi
    je .Ldone                   # if no remainder, done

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
