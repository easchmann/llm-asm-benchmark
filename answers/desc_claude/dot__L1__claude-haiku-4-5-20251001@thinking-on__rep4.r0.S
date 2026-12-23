.globl dot
dot:
    test %rdi, %rdi         # if n <= 0, return 0.0
    jle .Lzero
    
    cmp $3, %rdi            # if n <= 3, use scalar loop
    jle .Lscalar_init
    
    # AVX2 loop for n > 3 (process 4 elements at a time)
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator = 0.0
    xor %rcx, %rcx                # loop counter = 0
    
    # Calculate how many full 4-element chunks we have
    mov %rdi, %rax
    and $-4, %rax                 # round down to nearest multiple of 4
    
.Lavx_loop:
    cmp %rcx, %rax                # if rcx == (n/4)*4, done with chunks
    je .Lavx_done
    
    vmovupd (%rsi, %rcx, 8), %ymm1   # load 4 x values
    vmovupd (%rdx, %rcx, 8), %ymm2   # load 4 y values
    vmulpd %ymm2, %ymm1, %ymm1       # multiply x[i..i+3] * y[i..i+3]
    vaddpd %ymm1, %ymm0, %ymm0       # accumulate
    
    add $4, %rcx                  # process next 4 elements
    jmp .Lavx_loop
    
.Lavx_done:
    # Horizontal sum: convert ymm0 [a,b,c,d] to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1    # extract [c,d]
    addpd %xmm1, %xmm0               # add to [a,b] -> [a+c, b+d]
    movapd %xmm0, %xmm1
    psrldq $8, %xmm1                 # shift to get b+d in lower 64 bits
    addsd %xmm1, %xmm0               # final sum in xmm0[0:64]
    
    # Process remaining elements (0, 1, 2, or 3)
    cmp %rcx, %rdi
    je .Ldone
    
.Lremainder:
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    cmp %rcx, %rdi
    jne .Lremainder
    
    jmp .Ldone
    
    # Scalar loop for n <= 3
.Lscalar_init:
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
.Lscalar:
    cmp %rcx, %rdi
    je .Ldone
    
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .Lscalar
    
    # Return 0.0 for n <= 0
.Lzero:
    xorpd %xmm0, %xmm0
    
.Ldone:
    vzeroupper               # clear upper 128 bits of ymm registers
    ret
