    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Input: rdi = n, rsi = a, rdx = out
    # Uses SSE/AVX for vectorized prefix sum
    
    xor     eax, eax            # running sum accumulator (64-bit)
    mov     rcx, rdi            # rcx = n
    
    # Handle vectorized path for n >= 8
    cmp     rcx, 8
    jl      .Lscalar_loop
    
    # Process 8 elements at a time using AVX2
    vpxor   ymm0, ymm0, ymm0    # lower half vector sum (ymm0)
    vpxor   ymm1, ymm1, ymm1    # upper half vector sum (ymm1)
    
    mov     r8, rcx
    and     r8, -8              # r8 = n - (n % 8)
    
    xor     r9d, r9d            # vector loop index
.Lvector_loop:
    vmovdqu ymm2, [rsi + r9*8]
    vpaddq  ymm0, ymm0, ymm2    # prefix sum within vector
    vpermq  ymm3, ymm0, 0x93    # shuffle to compute exclusive prefix
    vpaddq  ymm4, ymm0, ymm3
    vpermq  ymm5, ymm4, 0x4E    # swap halves
    vpaddq  ymm0, ymm4, ymm5
    vpermq  ymm5, ymm0, 0x1B    # broadcast last element of lower half
    vpand   ymm6, ymm0, [rip .Lmask_lower]
    vpaddq  ymm0, ymm6, ymm5
    
    # Accumulate with previous running sum
    vpaddq  ymm0, ymm0, ymm7
    
    # Store the 8 results
    vmovdqu [rdx + r9*8], ymm0
    
    # Update running sum = last element of current vector
    vextracti128 xmm7, ymm0, 1
    vpermq  xmm6, xmm7, 0xFF   # extract last element (index 7)
    vmovq   rax, xmm6
    
    add     r9, 8
    cmp     r9, r8
    jl      .Lvector_loop
    
    # If n was exact multiple of 8, done
    cmp     rcx, r8
    je      .Ldone
    
    # Process remaining elements (0 to 7) scalar
    mov     rcx, r8             # start at index r8
.Lscalar_loop:
    mov     r8, [rsi + rcx*8]
    add     rax, r8
    mov     [rdx + rcx*8], rax
    inc     rcx
    cmp     rcx, rdi
    jl      .Lscalar_loop
    
.Ldone:
    ret

    .section .rodata
    .align 32
.Lmask_lower:
    .quad 0xFFFFFFFFFFFFFFFF
    .quad 0
    .quad 0
    .quad 0
    .size prefix_sum, .-prefix_sum
