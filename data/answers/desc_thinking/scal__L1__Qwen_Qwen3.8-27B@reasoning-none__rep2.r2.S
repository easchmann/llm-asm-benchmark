    .text
    .globl scal
    .type scal, @function

scal:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Save the caller-saved registers we will clobber: rsi, rdi
    # Also, we need to preserve xmm0? No, we can clobber xmm0 if we want, 
    # but let's be careful. Actually, we can just use xmm1 for 'a'.
    
    # Let's use:
    # rdi = n
    # rsi = pointer to x
    # xmm0 = a (from argument)
    
    # We need to iterate n times.
    # Let's save rsi since we'll use it as our loop counter or pointer.
    # Actually, let's just use rdi as counter and rsi as pointer.
    
    # Move a to xmm1 so we can use xmm0 freely or just keep it in xmm1
    movsd %xmm0, %xmm1
    
    # Loop
.Lloop:
    # Check if n == 0
    testq %rdi, %rdi
    je .Ldone
    
    # Load x[i]
    movsd (%rsi), %xmm0
    # Multiply
    mulsd %xmm1, %xmm0
    # Store back
    movsd %xmm0, (%rsi)
    
    # Increment pointer
    addq $8, %rsi
    # Decrement counter
    decq %rdi
    
    jmp .Lloop

.Ldone:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
