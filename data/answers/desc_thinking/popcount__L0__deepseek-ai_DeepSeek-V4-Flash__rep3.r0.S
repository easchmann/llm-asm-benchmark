.globl popcount
.type popcount, @function

popcount:
    # Function prologue
    pushq %rbp
    movq %rsp, %rbp
    
    # Save registers we use (callee-saved)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = n
    # rsi = a
    # rdx = counts
    
    testq %rdi, %rdi
    jle .Ldone                 # if n <= 0, return (though n >= 1 guaranteed)
    
    xorl %r8d, %r8d            # i = 0 (64-bit)
    
.Lloop:
    movq (%rsi,%r8,8), %rax    # load a[i]
    
    # Count set bits using popcnt instruction
    # Since we can use SSE2/AVX2, popcnt is part of SSE4.2 but we can implement
    # a SWAR-based counting method. However, since the requirement says can use
    # SSE2/AVX/AVX2 (not AVX-512), and popcnt instruction is actually SSE4.2,
    # we'll use a manual bit manipulation method to be safe.
    
    # Standard bit-counting via Kernighan's algorithm (loop until zero)
    xorl %ecx, %ecx            # count = 0
    testq %rax, %rax
    jz .Lstore                 # if v==0, skip loop
    
.Lpop_loop:
    movq %rax, %r9
    decq %r9
    andq %r9, %rax             # v &= v-1
    incq %rcx
    testq %rax, %rax
    jnz .Lpop_loop
    
.Lstore:
    movq %rcx, (%rdx,%r8,8)    # counts[i] = count
    
    incq %r8                   # i++
    cmpq %rdi, %r8
    jl .Lloop                  # loop while i < n
    
.Ldone:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size popcount, .-popcount
.section .note.GNU-stack,"",@progbits
