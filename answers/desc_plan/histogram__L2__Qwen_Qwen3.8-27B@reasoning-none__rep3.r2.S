    .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    #
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r14

    # Zero out hist[0..nbins-1]
    # We need to initialize hist to zeros since the problem states
    # "hist is output only and its initial contents are undefined."
    movq %rcx, %rbx         # rbx = hist pointer
    movq %rdx, %r12         # r12 = nbins (count to zero)

.Lzero_loop:
    cmpq $0, %r12
    jle .Lzero_done
    movq $0, (%rbx)
    addq $8, %rbx
    decq %r12
    jmp .Lzero_loop

.Lzero_done:
    # Now count elements in data and update hist
    movq %rsi, %rbx         # rbx = data pointer
    movq %rdi, %r14         # r14 = n (count)
    movq %rcx, %r12         # r12 = hist pointer (base for scatter)

.Lcount_loop:
    cmpq $0, %r14
    jle .Lcount_done
    # Load data element
    movq (%rbx), %rax       # rax = data[i]
    # Increment hist[data[i]]
    incq (%r12, %rax, 8)
    # Advance
    addq $8, %rbx
    decq %r14
    jmp .Lcount_loop

.Lcount_done:
    # Restore callee-saved registers
    popq %r14
    popq %r12
    popq %rbx

    ret

    .size histogram, .-histogram
