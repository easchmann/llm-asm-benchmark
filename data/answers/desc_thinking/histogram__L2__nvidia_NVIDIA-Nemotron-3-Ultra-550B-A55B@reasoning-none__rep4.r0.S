.section .text
.globl histogram
.type histogram, @function
histogram:
    # Function arguments (System V AMD64 ABI):
    # RDI = n (long)
    # RSI = data (const long*)
    # RDX = nbins (long)
    # RCX = hist (long*)

    # Save callee-saved registers we intend to use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Initialize hist array to zero
    # RDX = nbins
    testq %rdx, %rdx
    jle .L_init_done

    movq %rcx, %rdi        # RDI = hist (destination)
    xorl %eax, %eax        # RAX = 0 (value to store)
    movq %rdx, %rcx        # RCX = nbins (count for rep stosq)
    cld
    rep stosq

.L_init_done:
    # Main histogram computation loop
    # RDI = n (loop counter)
    # RSI = data (source array)
    # RCX = hist (destination array, base address)
    # RDX = nbins (not strictly needed in loop, but kept for bounds context)

    movq %rdi, %rbx        # RBX = n (loop counter)
    movq %rsi, %r12        # R12 = data pointer
    movq %rcx, %r13        # R13 = hist base pointer

    testq %rbx, %rbx
    jle .L_loop_done

.L_loop:
    # Load data[i]
    movq (%r12), %r14      # R14 = data[i] (bin index)
    addq $8, %r12          # data++

    # Increment hist[bin]
    # Address = R13 + R14 * 8
    incq (%r13, %r14, 8)

    decq %rbx
    jne .L_loop

.L_loop_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx

    ret
.size histogram, .-histogram
