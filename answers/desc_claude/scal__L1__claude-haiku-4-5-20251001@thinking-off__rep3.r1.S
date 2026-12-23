.globl scal
.type scal, @function

scal:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # xmm0 = a (scalar double to multiply)
    # rsi = x (pointer to array of doubles)
    
    # Handle n <= 0
    cmp $0, %rdi
    jle .L_done
    
    # Broadcast scalar a to all 4 positions in a 256-bit register
    vbroadcastsd %xmm0, %ymm0
    
    # Save the scalar value in xmm1 for use in remainder loop
    movsd %xmm0, %xmm1
    
    # Calculate number of complete 4-element chunks
    mov %rdi, %rax
    shr $2, %rax        # rax = n / 4
    
    # Process 4 elements at a time
    xor %rcx, %rcx      # rcx = element counter
    cmp $0, %rax
    je .L_remainder
    
.L_avx2_loop:
    # Load 4 doubles, multiply by ymm0, store back
    vmulpd (%rsi, %rcx, 8), %ymm0, %ymm2
    vmovupd %ymm2, (%rsi, %rcx, 8)
    add $4, %rcx
    cmp %rax, %rcx
    jl .L_avx2_loop
    
.L_remainder:
    # Calculate remaining elements: n % 4
    mov %rdi, %rax
    and $3, %rax        # rax = n % 4
    
    # Process remaining elements one by one with SSE2
    cmp $0, %rax
    je .L_done
    
    xor %r8, %r8        # r8 = counter for remainder loop
    
.L_sse2_loop:
    # Load x[rcx + r8], multiply by xmm1, store back
    mulsd (%rsi, %rcx, 8), %xmm1
    movsd %xmm1, (%rsi, %rcx, 8)
    
    # Reload xmm1 with original scalar for next iteration
    movsd %xmm0, %xmm1
    
    add $1, %rcx
    add $1, %r8
    cmp %rax, %r8
    jl .L_sse2_loop
    
.L_done:
    # vzeroupper to clear upper halves of YMM registers
    vzeroupper
    ret
