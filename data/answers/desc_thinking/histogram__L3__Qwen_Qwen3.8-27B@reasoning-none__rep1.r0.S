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
    # nbins * 8 bytes
    movq    %r14, %rbx
    movq    %r15, %rdi
    xorl    %eax, %eax
    movq    %rbx, %rcx
    shlq    $3, %rcx        # rcx = nbins * 8
    call    memset

    # Now process data: for i = 0..n-1, hist[data[i]]++
    movq    %r13, %rsi      # rsi = data pointer
    movq    %r12, %rbx      # rbx = n (counter)
    testq   %rbx, %rbx
    jle     .Ldone

.Lloop:
    # Load data[i]
    movq    (%rsi), %rax    # rax = data[i]
    # rax is in [0, nbins-1], use as index
    leaq    (%r15,%rax,8), %rdi   # &hist[data[i]]
    lock
    addl    $1, (%rdi)            # hist[data[i]]++ (using 32-bit add for atomicity; but no concurrency, so plain addq is fine)
    # Actually since no concurrency, we can use:
    # addq $1, (%rdi)
    # But let's just do:
    movl    (%rdi), %eax
    addl    $1, %eax
    movl    %eax, (%rdi)

    addq    $8, %rsi
    decq    %rbx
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
