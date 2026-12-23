    .file "histogram.S"
    .globl histogram
    .type histogram, @function
    .text

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save callee-saved registers
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11

    # Load arguments into callee-saved registers
    mov    %rdi, %r12     # r12 = n
    mov    %rsi, %r13     # r13 = data
    mov    %rdx, %r14     # r14 = nbins
    mov    %rcx, %r15     # r15 = hist

    # Step 1: Zero out hist[0..nbins-1]
    # Use a simple loop to set each element to 0
    test   %r14, %r14
    jle    .Lzero_done
    mov    %r15, %r10     # r10 = pointer to current hist element
    mov    %r14, %r11     # r11 = counter
.Lzero_loop:
    movq   $0, (%r10)
    add    $8, %r10
    dec    %r11
    jnz    .Lzero_loop
.Lzero_done:

    # Step 2: Count occurrences
    # for i = 0; i < n; i++
    #     val = data[i]
    #     hist[val]++
    test   %r12, %r12
    jle    .Lcount_done
    xor    %r11, %r11     # r11 = i = 0
.Lcount_loop:
    mov    (%r13, %r11, 8), %rax   # rax = data[i]
    addq   $1, (%r15, %rax, 8)     # hist[data[i]]++
    inc    %r11
    cmp    %r12, %r11
    jne    .Lcount_loop
.Lcount_done:

    # Restore callee-saved registers
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack, "", @progbits
