.globl scal
scal:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # xmm0 = a (scaling factor, double)
    # rsi = x (pointer to array of doubles)
    
    # Broadcast the scalar a to fill a 256-bit YMM register
    # to process 4 doubles (256 bits / 64 bits per double) at a time
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize element counter
    xor %rcx, %rcx
    
    # Calculate number of complete 4-element blocks
    # rax = n & ~3 (n rounded down to nearest multiple of 4)
    mov %rdi, %rax
    and $~3, %rax
    
    # Process 4 elements at a time with AVX2
.loop_4:
    cmp %rax, %rcx
    jge .do_remainder
    
    # Load 4 doubles from x[rcx], x[rcx+1], x[rcx+2], x[rcx+3]
    # Address: rsi + rcx*8
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    # Multiply each of the 4 doubles by a
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store results back to memory
    vmovupd %ymm1, (%rsi, %rcx, 8)
    
    # Advance counter by 4 elements
    add $4, %rcx
    jmp .loop_4
    
.do_remainder:
    # Process remaining 0-3 elements with scalar operations
.loop_1:
    cmp %rdi, %rcx
    jge .done
    
    # Load single double from x[rcx]
    movsd (%rsi, %rcx, 8), %xmm1
    
    # Multiply by a
    mulsd %xmm0, %xmm1
    
    # Store back
    movsd %xmm1, (%rsi, %rcx, 8)
    
    # Advance counter by 1
    add $1, %rcx
    jmp .loop_1
    
.done:
    ret
