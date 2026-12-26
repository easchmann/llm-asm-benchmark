	.file	"histogram.S"
	.text
	.globl	histogram
	.type	histogram, @function

histogram:
# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # Initialize hist[0..nbins-1] to 0
    # Use a loop instead of calling memset since we cannot call other functions
    movq    %r15, %rax
    movq    %r14, %rcx      # rcx = nbins (count)
    testq   %rcx, %rcx
    jle     .Linit_done

.Linit_loop:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Linit_loop

.Linit_done:
    # Now process data: for i = 0..n-1, hist[data[i]]++
    movq    %r13, %rax      # rax = data pointer
    movq    %r12, %rcx      # rcx = n (counter)
    testq   %rcx, %rcx
    jle     .Ldone

.Lloop:
    # Load data[i]
    movq    (%rax), %r8     # r8 = data[i]
    # r8 is in [0, nbins-1], use as index
    leaq    (%r15,%r8,8), %rdi   # &hist[data[i]]
    # Increment hist[data[i]]
    addq    $1, (%rdi)

    addq    $8, %rax
    decq    %rcx
    jne     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
