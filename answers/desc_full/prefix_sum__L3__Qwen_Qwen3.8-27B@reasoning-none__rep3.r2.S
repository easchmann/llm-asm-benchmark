.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments (System V x86-64):
    # %rdi = n
    # %rsi = a (input array)
    # %rdx = out (output array)
    
    # Save callee-saved registers: rbx, r12, r13, r14
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rsi, %r12    # a
    movq %rdx, %r13    # out
    
    # Running sum in %rax
    xorq %rax, %rax
    
    # Pointer to current element in a: %rbx
    # Pointer to current element in out: %rcx
    movq %r12, %rbx
    movq %r13, %rcx
    
    # Use %r14 as the end pointer
    leaq (%r12, %rdi, 8), %r14
    
.Lloop:
    # Load a[i]
    movq (%rbx), %r11
    
    # Add to running sum
    addq %r11, %rax
    
    # Store to out[i]
    movq %rax, (%rcx)
    
    # Advance pointers
    addq $8, %rbx
    addq $8, %rcx
    
    # Check if done
    cmpq %rbx, %r14
    jne .Lloop
    
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret

.size prefix_sum, .-prefix_sum
