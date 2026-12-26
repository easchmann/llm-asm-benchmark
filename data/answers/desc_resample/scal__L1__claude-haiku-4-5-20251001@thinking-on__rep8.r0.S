.globl scal
scal:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (number of elements)
    #   xmm0 = a (scalar multiplier)
    #   rsi = x (pointer to array of doubles)
    
    # Early exit if n <= 0
    test %rdi, %rdi
    jz .done
    
    # Compute number of complete 4-element chunks
    mov %rdi, %r9
    shr $2, %r9
    
    # If no complete chunks, skip to remainder processing
    test %r9, %r9
    jz .remainder
    
    # Broadcast scalar to all 4 doubles in ymm1
    vbroadcastsd %xmm0, %ymm1
    
    # Initialize element index
    xor %rax, %rax
    
    # Process 4 elements at a time using AVX2
.loop_4:
    vmovupd (%rsi, %rax, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi, %rax, 8)
    add $4, %rax
    dec %r9
    jnz .loop_4
    
    # Process remaining 0-3 elements
.remainder:
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .done
    
    # Compute starting index for remaining elements
    mov %rdi, %rcx
    and $-4, %rcx
    
    # Initialize counter
    xor %r10, %r10
    
    # Process each remaining element
.loop_1:
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rcx, 8)
    inc %rcx
    inc %r10
    cmp %r10, %rax
    jg .loop_1
    
.done:
    ret
