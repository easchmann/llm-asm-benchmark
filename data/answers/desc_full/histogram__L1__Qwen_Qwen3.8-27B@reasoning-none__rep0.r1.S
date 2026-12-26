    .text
    .globl histogram
    .type histogram, @function

histogram:
    # %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # Zero out hist: nbins * 8 bytes
    # Use rep stosq
    movq    %r15, %rdi      # dest = hist
    movq    %r14, %rcx      # count = nbins
    xorl    %eax, %eax      # 0
    rep stosq

    # Process data
    xorq    %rbx, %rbx      # rbx = i = 0
.Lloop:
    cmpq    %r12, %rbx      # i >= n?
    jge     .Ldone
    movq    (%r13, %rbx, 8), %rax   # data[i]
    leaq    (%r15, %rax, 8), %rcx   # &hist[data[i]]
    lock incq (%rcx)              # hist[data[i]] += 1
    incq    %rbx
    jmp     .Lloop
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
