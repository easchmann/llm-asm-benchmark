    .file   "nrm2.S"
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # Save n in rcx
    mov     rcx, rdi

    # Compute rax = n & -4 (round down to multiple of 4)
    mov     rax, rdi
    and     rax, -4

    # Initialize accumulator ymm0 to zero
    vzeroupper
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles at a time
    test    rax, rax
    je      .Lscalar_start

    mov     rdi, $0

.Lvector_loop:
    vmovupd ymm1, (rsi, rdi, 8)
    vmulpd  ymm1, ymm1, ymm1
    vaddpd  ymm0, ymm0, ymm1
    add     rdi, $4
    cmp     rdi, rax
    jl      .Lvector_loop

    # Reduce ymm0 (4 doubles) into xmm0
    # ymm0 contains [s0, s1, s2, s3] (low to high 64-bit lanes)
    # We want s0 + s1 + s2 + s3

    # Extract low 128 bits: [s0, s1]
    vmovlpd xmm0, ymm0
    # Extract high 128 bits: [s2, s3]
    vmovhpd xmm1, ymm0

    # Add corresponding pairs: [s0+s2, s1+s3]
    vaddpd  xmm0, xmm0, xmm1

    # Now sum the two doubles in xmm0
    # Extract high double (s1+s3)
    vmovshd xmm1, xmm0
    vaddsd  xmm0, xmm0, xmm1

.Lscalar_start:
    # Scalar tail: process remaining elements from rax to n-1
    mov     rdx, rax

    test    rdx, rdx
    je      .Lcheck_scalar

    # If rax < rcx (n), we have scalar elements to process
    cmp     rdx, rcx
    jge     .Ldone

.Lscalar_loop:
    # Load x[rdx], square it, add to xmm0
    vmulsd  xmm1, (rsi, rdx, 8), (rsi, rdx, 8)
    vaddsd  xmm0, xmm0, xmm1
    inc     rdx
    cmp     rdx, rcx
    jl      .Lscalar_loop

.Ldone:
    vsqrtsd xmm0, xmm0, xmm0
    vzeroupper
    ret

.Lcheck_scalar:
    # rdx == 0, check if we need scalar loop (i.e., n > 0)
    # Since n >= 1, if rax == 0 then n is 1, 2, or 3
    test    rcx, rcx
    jle     .Ldone
    jmp     .Lscalar_loop

    .size nrm2, .-nrm2
