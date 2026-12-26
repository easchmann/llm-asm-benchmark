.globl dot
.text

dot:
    # rdi = n
    # rsi = x (pointer to doubles)
    # rdx = y (pointer to doubles)
    # Return value in xmm0
    
    cmp $4, %rdi
    jl scalar_loop_main
    
    # AVX2 fast path
    vxorpd %ymm0, %ymm0, %ymm0    # Accumulator for 4 doubles
    
    mov %rdi, %rcx
    shr $2, %rcx                  # rcx = number of 4-element blocks
    
    xor %rax, %rax               # Block counter
    
avx_loop:
    cmp %rax, %rcx
    jbe avx_done
    
    # Load and multiply
    vmovupd (%rsi, %rax, 8), %ymm1
    vmovupd (%rdx, %rax, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    
    # Accumulate
    vaddpd %ymm1, %ymm0, %ymm0
    
    add $4, %rax
    jmp avx_loop
    
avx_done:
    # Reduce ymm0 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # Handle remaining 1-3 elements
    mov %rdi, %rax
    and $3, %rax
    jz done
    
    mov %rdi, %rcx
    sub %rax, %rcx
    
scalar_remainder:
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    cmp %rdi, %rcx
    jl scalar_remainder
    
    jmp done
    
scalar_loop_main:
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    
scalar_loop:
    cmp %rdi, %rcx
    jge done
    
    movsd (%rsi, %rcx, 8), %xmm1
    movsd (%rdx, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp scalar_loop
    
done:
    vzeroupper
    ret
