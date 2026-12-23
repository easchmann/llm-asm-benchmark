.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # System V calling convention:
    # rdi = n
    # rsi = a (const long *)
    # rdx = out (long *)
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # r12 = a
    movq %rsi, %r12
    # r13 = out  
    movq %rdx, %r13
    # rbx = n
    movq %rdi, %rbx
    
    # r10 = running sum (caller-saved, we're in our function so it's fine)
    xorl %eax, %eax
    movq %rax, %r10
    
    # Use r12 for a pointer, r13 for out pointer, rbx as counter
    
.Lloop:
    cmpq $0, %rbx
    je .Ldone
    
    # Load a[i]
    movq (%r12), %rax
    
    # Add to running sum
    addq %rax, %r10
    
    # Store to out[i]
    movq %r10, (%r13)
    
    # Advance pointers
    addq $8, %r12
    addq $8, %r13
    
    # Decrement counter
    decq %rbx
    
    jmp .Lloop
    
.Ldone:
    # Restore registers
    popq %r13
    popq %r12
    popq %rbx
    
    ret
.size prefix_sum, .-prefix_sum
