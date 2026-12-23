.globl scal
.type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    
    # Broadcast a into ymm1 for AVX operations
    # Store a to stack and broadcast from memory
    subq $8, %rsp
    movsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm1
    addq $8, %rsp
    
    # Compute q = n / 4 (number of full AVX chunks)
    movq %rdi, %rcx
    shrq $2, %rcx          # rcx = n >> 2 = n / 4
    
    # Loop over full AVX chunks (4 doubles each)
    testq %rcx, %rcx
    je .Lavx_done
    
    .Lavx_loop:
        vmovupd (%rsi), %ymm0
        vmulpd %ymm0, %ymm1, %ymm0    # AT&T: vmulpd src1, src2, dest → dest = src1 * src2
        vmovupd %ymm0, (%rsi)
        addq $32, %rsi
        decq %rcx
        jnz .Lavx_loop
    
    .Lavx_done:
    
    # Remainder = n % 4
    movq %rdi, %rax
    andq $3, %rax          # rax = n & 3 (remainder 0..3)
    
    # Handle SSE part if remainder >= 2
    cmpq $2, %rax
    jb .Lscalar_tail
    
    # Process 2 doubles with SSE
    # Use xmm1 which has a in both lanes (lower 128 bits of ymm1)
    movupd (%rsi), %xmm2
    mulpd %xmm1, %xmm2    # AT&T: mulpd src, dest → dest = src * dest (two-operand form)
    movupd %xmm2, (%rsi)
    addq $16, %rsi
    subq $2, %rax
    
    .Lscalar_tail:
    
    # Handle remaining scalar element if remainder == 1
    testq %rax, %rax
    je .Ldone
    
    movsd (%rsi), %xmm3
    mulsd %xmm0, %xmm3    # AT&T: mulsd src, dest → dest = src * dest (two-operand form)
    movsd %xmm3, (%rsi)
    
    .Ldone:
    vzeroupper             # clear upper bits of YMM registers
    ret
.size scal, .-scal
