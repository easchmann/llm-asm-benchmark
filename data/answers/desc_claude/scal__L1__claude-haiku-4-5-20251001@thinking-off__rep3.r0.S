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
    
    # Check if we can use AVX2 (process 4 doubles at once)
    # We'll use a simple approach: process 4 elements at a time with AVX2,
    # then handle remainder with SSE2
    
    # Broadcast scalar a to all 4 positions in a 256-bit register
    vbroadcastsd %xmm0, %ymm0
    
    # Calculate number of complete 4-element chunks
    mov %rdi, %rax
    shr $2, %rax        # rax = n / 4
    
    # Process 4 elements at a time
    xor %rcx, %rcx      # rcx = loop counter
    cmp $0, %rax
    je .L_remainder
    
.L_avx2_loop:
    vmulpd (%rsi, %rcx, 8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)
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
    
    mov %rcx, %r8       # r8 = starting index for remainder
    xor %rcx, %rcx      # rcx = counter for remainder loop
    
.L_sse2_loop:
    mulsd (%rsi, %r8, 8), %xmm0
    movsd %xmm0, (%rsi, %r8, 8)
    add $1, %r8
    add $1, %rcx
    cmp %rax, %rcx
    jl .L_sse2_loop
    
.L_done:
    # vzeroupper to clear upper halves of YMM registers
    vzeroupper
    ret
