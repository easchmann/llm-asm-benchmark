    .section .text
    .globl histogram
    .type histogram, @function
histogram:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # data
    movq    %rdx, %r13      # nbins
    movq    %rcx, %r14      # hist

    # Zero out hist: memset hist, 0, nbins * 8
    movq    %r14, %rdi      # dest
    movq    %r13, %rcx      # number of 8-byte words
    xorl    %eax, %eax      # value = 0
    rep stosq

    # Process data elements
    xorl    %ecx, %ecx      # i = 0
.Lloop:
    movq    (%r12,%rcx,8), %rax   # data[i]
    leaq    (%r14,%rax,8), %rdx   # &hist[data[i]]
    incq    (%rdx)                # hist[data[i]]++
    incq    %rcx                  # i++
    cmpq    %rbx, %rcx
    jb      .Lloop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size histogram, .-histogram
