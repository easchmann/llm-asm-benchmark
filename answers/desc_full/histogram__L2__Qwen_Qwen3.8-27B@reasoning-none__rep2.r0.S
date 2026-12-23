    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n
    #   %rsi = data (const long *)
    #   %rdx = nbins
    #   %rcx = hist (long *)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = data
    movq %rdx, %r14      # r14 = nbins
    movq %rcx, %r15      # r15 = hist

    # Zero out hist array: nbins longs
    # Use a simple loop with 8-byte stores
    movq %r14, %rax      # rax = nbins (number of longs to zero)
    movq $0, %rcx        # counter
    jmp 1f
    .align 4
1:
    cmpq %rax, %rcx
    je 2f
    movq $0, (%r15,%rcx,8)
    incq %rcx
    jmp 1b
    2:

    # Process data: for each element in data[0..n-1], increment hist[data[i]]
    movq $0, %r11        # r11 = index i
    jmp 3f
    .align 4
3:
    cmpq %r12, %r11
    je 4f
    movq (%r13,%r11,8), %rbx   # rbx = data[i], between 0 and nbins-1
    # Increment hist[rbx]
    # hist[rbx] is at hist + rbx * 8
    leaq (%r15,%rbx,8), %r10
    addq $1, (%r10)
    incq %r11
    jmp 3b
    4:

    # Restore and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size histogram, .-histogram
