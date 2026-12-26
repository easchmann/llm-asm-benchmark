# histogram - count occurrences of each value in data
# void histogram(long n, const long *data, long nbins, long *hist)
    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Save callee-saved registers that we will modify
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move parameters to callee-saved registers
    movq    %rdi, %r12   # n
    movq    %rsi, %r13   # data
    movq    %rdx, %r14   # nbins
    movq    %rcx, %r15   # hist

    # Zero out the histogram array
    movq    %r15, %rdi   # destination = hist
    movq    %r14, %rcx   # count = nbins
    xorl    %eax, %eax   # value = 0
    rep     stosq         # hist[0..nbins-1] = 0

    # Count occurrences of each value in data
    xorl    %r8d, %r8d   # i = 0
.Lcount:
    cmpq    %r12, %r8
    jge     .Ldone
    movq    (%r13, %r8, 8), %r9   # load data[i]
    incq    (%r15, %r9, 8)        # hist[data[i]]++
    incq    %r8
    jmp     .Lcount

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size histogram, .-histogram
