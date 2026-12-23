    .file   "nrm2.S"
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Save n in rcx
    mov     rcx, rdi

    # Compute n & -4
    mov     rax, rdi
    and     rax, -4

    # ymm0 = 0
    vzeroupper
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles at a time
    # rax = number of elements to process in vector loop (n & -4)
    # rdi = index i (in elements)
    # rsi = pointer x
    test    rax, rax
    je      .Lscalar_loop

    mov     rdi, 0

.Lvector_loop:
    vmovupd ymm1, (rsi, rdi, 8)
    vmulpd  ymm1, ymm1, ymm1
    vaddpd  ymm0, ymm0, ymm1
    add     rdi, 4
    cmp     rdi, rax
    jl      .Lvector_loop

    # Reduce ymm0 (4 doubles) into xmm0
    # ymm0 = [s0, s1, s2, s3] where s0 is the lowest address.
    # Load low 128 bits
    vmovloaps xmm0, ymm0    # xmm0 = [s0, s1]
    # Load high 128 bits
    vmovhps   xmm1, ymm0    # xmm1 = [s2, s3]
    
    # Add corresponding lanes
    vaddpd    xmm0, xmm0, xmm1    # xmm0 = [s0+s2, s1+s3]
    
    # Sum the two lanes in xmm0
    # We want (s0+s2) + (s1+s3)
    # Extract the high double and add
    vmovh_sd  xmm1, xmm0, xmm0    # xmm1 low = xmm0 high = s1+s3
    vaddsd    xmm0, xmm0, xmm1    # xmm0 = (s0+s2) + (s1+s3)

    # Scalar tail: process remaining elements (n - (n & -4))
    # rcx = original n
    # rdi = rax = n & -4 (number of elements processed in vector loop)
.Lscalar_loop:
    # rdi currently holds the number of elements processed by the vector loop
    # But we need to use a counter for the scalar loop
    # Let's use rdx as the index for the scalar loop
    # The scalar loop starts at index rax (which is n & -4)
    # And goes up to n (rcx)
    
    # Actually, rdi was the counter for the vector loop, so rdi == rax
    # We need to process from rax to n-1
    mov     rdx, rax

.Lscalar_tail:
    cmp     rdx, rcx
    jge     .Lend
    vmulsd  xmm1, (rsi, rdx, 8), (rsi, rdx, 8)
    vaddsd  xmm0, xmm0, xmm1
    inc     rdx
    jmp     .Lscalar_tail

.Lend:
    vsqrtsd xmm0, xmm0, xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
