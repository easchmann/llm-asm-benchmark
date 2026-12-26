    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, rsi = a, rdx = out

    # Setup
    movq %rdi, %r8          # r8 = n / 4 (number of full groups)
    shrq $2, %r8
    movq %rdi, %r9          # r9 = n & 3 (remainder)
    andq $3, %r9

    xorq %r15, %r15         # r15 = carry (running sum)

    # Main loop: process 4 elements per iteration
    xorl %ecx, %ecx         # rcx = loop counter (i for groups)
    testq %r8, %r8
    jz .Ltail_setup

.Lmain_loop:
    # Process group starting at a[4*rcx]
    movq (%rsi,%rcx,8), %rax       # a[4*rcx]     (note: offset 8*4*rcx = 32*rcx)
    addq %rax, %r15
    movq %r15, (%rdx,%rcx,8)

    movq 8(%rsi,%rcx,8), %rax      # a[4*rcx+1]
    addq %rax, %r15
    movq %r15, 8(%rdx,%rcx,8)

    movq 16(%rsi,%rcx,8), %rax     # a[4*rcx+2]
    addq %rax, %r15
    movq %r15, 16(%rdx,%rcx,8)

    movq 24(%rsi,%rcx,8), %rax     # a[4*rcx+3]
    addq %rax, %r15
    movq %r15, 24(%rdx,%rcx,8)

    # Increment counter by 4 (each iteration processes 4 elements)
    addq $4, %rcx
    cmpq %r8, %rcx
    jb .Lmain_loop

.Ltail_setup:
    # Process tail elements (r9 = count from 0 to 3)
    testq %r9, %r9
    jz .Ldone

    # Compute base offset for tail: r8 groups x 4 elements each
    imulq $4, %r8, %r10            # r10 = total elements processed so far
    addq %r10, %rsi                # rsi = a + processed_count
    addq %r10, %rdx                # rdx = out + processed_count

    xorl %ecx, %ecx                # rcx = tail counter
.Ltail_loop:
    movq (%rsi,%rcx,8), %rax
    addq %rax, %r15
    movq %r15, (%rdx,%rcx,8)
    incq %rcx
    cmpq %r9, %rcx
    jb .Ltail_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size prefix_sum, .-prefix_sum
