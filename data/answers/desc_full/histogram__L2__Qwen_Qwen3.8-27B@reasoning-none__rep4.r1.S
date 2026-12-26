    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist
#
# We need to preserve all callee-saved registers:
#   rbx, rbp, r12, r13, r14, r15, rsp (implicit)

    .p2align 4
histogram:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushfq

    # Save arguments in callee-saved registers
    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %r13       # r13 = data
    movq    %rdx, %r14       # r14 = nbins
    movq    %rcx, %r15       # r15 = hist (base pointer)

    # Zero hist[0..nbins-1]
    # Use a loop to zero out the histogram
    movq    %r14, %rcx
    testq   %rcx, %rcx
    je      .Lzero_done

    movq    %r15, %rax
    xorq    %rdx, %rdx

.Lzero_loop:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lzero_loop

.Lzero_done:
    # Count: iterate over data and increment hist[data[i]]
    testq   %r12, %r12
    je      .Ldone

    movq    %r13, %rax       # rax = pointer to current data element
    xorq    %rcx, %rcx       # rcx = loop counter (0 to n-1)
    movq    %r12, %rdx       # rdx = n (total count)

.Lcount_loop:
    movq    (%rax), %rsi
    leaq    (%r15, %rsi, 8), %rbx
    lock    addq    $1, (%rbx)
    addq    $8, %rax
    incq    %rcx
    cmpq    %rdx, %rcx
    jne     .Lcount_loop

.Ldone:
    popfq
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size histogram, .-histogram
