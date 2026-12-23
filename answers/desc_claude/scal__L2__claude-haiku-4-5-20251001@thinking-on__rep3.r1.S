.text
.globl scal

scal:
    # Arguments:
    # rdi = n (number of elements)
    # xmm0 = a (scalar double)
    # rsi = x (pointer to array of doubles)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .done
    
    # Broadcast scalar a to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Initialize loop counter to 0
    xor %rcx, %rcx
    
    # Process 4 elements at a time with AVX2
.loop_vec:
    # Check if we can process 4 more elements (rcx + 4 <= n)
    lea 4(%rcx), %rax
    cmp %rax, %rdi
    jl .loop_scalar
    
    # Load 4 consecutive doubles from x[rcx..rcx+3]
    vmovupd (%rsi, %rcx, 8), %ymm1
    
    # Multiply by scalar: ymm1 = ymm0 * ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store back to x
    vmovupd %ymm1, (%rsi, %rcx, 8)
    
    # Advance counter by 4
    add $4, %rcx
    jmp .loop_vec
    
    # Process remaining 0-3 elements one at a time
.loop_scalar:
    # Check if any elements remain (exit when rcx >= rdi)
    cmp %rdi, %rcx
    jge .done
    
    # Load one double from x[rcx]
    movsd (%rsi, %rcx, 8), %xmm1
    
    # Multiply by scalar
    mulsd %xmm0, %xmm1
    
    # Store back to x[rcx]
    movsd %xmm1, (%rsi, %rcx, 8)
    
    # Advance counter by 1
    inc %rcx
    jmp .loop_scalar
    
.done:
    ret
