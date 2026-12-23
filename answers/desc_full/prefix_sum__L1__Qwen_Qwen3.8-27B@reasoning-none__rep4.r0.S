.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # System V calling convention:
    # rdi = n
    # rsi = a (const long *)
    # rdx = out (long *)
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    
    # Save the original arguments
    movq %rdi, %r14  # n
    movq %rsi, %r15  # a
    movq %rdx, %r12  # out
    
    # Initialize sum to 0
    xorl %eax, %eax
    movq %rax, %r10  # r10 = running sum
    
    # Loop: process one element at a time
    # We'll use a simple loop for correctness and simplicity.
    # For a production implementation, we'd use SIMD, but prefix sum
    # is inherently sequential due to the dependency.
    
    xorl %ecx, %ecx  # i = 0
    
.Lloop:
    cmpq %rcx, %r14
    jge .Ldone
    
    # Load a[i]
    movq (%r15,%rcx,8), %rax
    
    # Add to running sum
    addq %rax, %r10
    
    # Store to out[i]
    movq %r10, (%r12,%rcx,8)
    
    # Increment i
    incq %rcx
    
    jmp .Lloop
    
.Ldone:
    # Restore registers
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    ret
.size prefix_sum, .-prefix_sum
