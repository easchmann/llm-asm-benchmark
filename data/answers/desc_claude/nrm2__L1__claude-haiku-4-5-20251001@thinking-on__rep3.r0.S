.globl nrm2
nrm2:
    # rdi = n (count)
    # rsi = x (pointer to double array)
    
    test %rdi, %rdi
    jle .return_zero
    
    # Initialize accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0
    
    mov %rdi, %rcx
    shr $2, %rcx          # rcx = n / 4
    jz .no_avx2_loop
    
    xor %rax, %rax        # rax = element index
    
.loop_avx2:
    # Load 4 doubles and accumulate their squares
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %rax
    loop .loop_avx2
    
.no_avx2_loop:
    # Sum the 4 doubles in ymm0
    # Extract upper 128 bits (2 doubles) and add to lower 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Horizontal add to sum the 2 doubles
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Process remaining elements (n % 4)
    mov %rdi, %rcx
    and $3, %rcx
    jz .compute_sqrt
    
.loop_remainder:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    loop .loop_remainder
    
.compute_sqrt:
    # xmm0 contains sum of squares, compute sqrt
    sqrtsd %xmm0, %xmm0
    ret
    
.return_zero:
    xorpd %xmm0, %xmm0
    ret
