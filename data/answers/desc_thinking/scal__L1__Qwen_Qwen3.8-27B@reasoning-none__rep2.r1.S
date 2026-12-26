    .text
    .globl scal
    .type scal, @function
scal:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double *)
    
    # Load the scalar 'a' from xmm0 into a register for multiplication
    # a is already in xmm0 per calling convention
    
    # Load n into a register
    mov %rdi, %rcx
    
    # Load the pointer to x
    mov %rdx, %rsi
    
    # Save xmm0 (contains a) since we'll be using xmm0 in the loop
    # Actually, let's use a different approach - load a from xmm0 at the start
    movsd %xmm0, %xmm1  # Store a in xmm1 to preserve it
    
    # Loop: multiply each element
    .Lloop_start:
    test %rcx, %rcx
    je .Lloop_done
    
    # Load x[i]
    movsd (%rsi), %xmm0
    # Multiply by a
    mulsd %xmm1, %xmm0
    # Store back
    movsd %xmm0, (%rsi)
    
    # Advance pointer and decrement count
    addq $8, %rsi
    decq %rcx
    
    jmp .Lloop_start
    
    .Lloop_done:
    ret
    
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
