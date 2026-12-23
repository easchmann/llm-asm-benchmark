    .text
    .globl scal
    .type scal, @function
scal:
    # System V calling convention:
    # rdi = n (long)
    # rsi = a (double)
    # rdx = x (double *)
    
    # Load the scalar 'a' into an XMM register
    movsd %rsi, %xmm0
    
    # Load n into a register
    mov %rdi, %rcx
    
    # Load the pointer to x
    mov %rdx, %rsi
    
    # Loop: multiply each element
    # We'll use a simple scalar loop first, then potentially unroll
    # Let's do a straightforward loop with SSE2
    
    .Lloop_start:
    test %rcx, %rcx
    je .Lloop_done
    
    # Load x[i]
    movsd (%rsi), %xmm1
    # Multiply by a
    mulsd %xmm0, %xmm1
    # Store back
    movsd %xmm1, (%rsi)
    
    # Advance pointer and decrement count
    addq $8, %rsi
    decq %rcx
    
    jmp .Lloop_start
    
    .Lloop_done:
    ret
    
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
