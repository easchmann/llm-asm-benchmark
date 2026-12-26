    .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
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

    # Step 1: Zero out hist[0..nbins-1]
    testq   %r14, %r14
    jle     .Lmain_loop

    xorl    %eax, %eax
.Lzero:
    cmpq    %r14, %rax
    jge     .Lmain_loop
    movq    $0, 8(%r15,%rax,8)
    incq    %rax
    jmp     .Lzero

.Lmain_loop:
    # Step 2: For each i in 0..n-1: hist[data[i]] += 1
    testq   %r12, %r12
    jle     .Ldone

    xorq    %rbx, %rbx
.Liter:
    cmpq    %r12, %rbx
    jge     .Ldone
    movq    (%r13,%rbx,8), %rax    # rax = data[i]
    addq    $1, 8(%r15,%rax,8)
    incq    %rbx
    jmp     .Liter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
