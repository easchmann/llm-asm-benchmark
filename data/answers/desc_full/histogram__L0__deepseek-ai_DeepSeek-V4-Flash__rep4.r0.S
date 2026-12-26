    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Function arguments:
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Zero out hist[0..nbins-1]
    movq    %rdx, %r9          # r9 = nbins
    xorl    %eax, %eax
.Lzero_loop:
    cmpq    %r9, %rax
    jge     .Lzero_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    # Process data
    movq    %rdi, %r8          # r8 = n
    xorl    %r10d, %r10d       # r10 = i = 0

.Ldata_loop:
    cmpq    %r8, %r10
    jge     .Ldone

    # Load data[i]
    movq    (%rsi,%r10,8), %rax
    # Increment hist[rax]
    incq    (%rcx,%rax,8)

    incq    %r10
    jmp     .Ldata_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size histogram, .-histogram
