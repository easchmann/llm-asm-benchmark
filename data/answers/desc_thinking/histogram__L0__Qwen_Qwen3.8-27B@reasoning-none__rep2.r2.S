    .section .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Store arguments in callee-saved registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # Zero out hist[0..nbins-1]
    # Use rep stosq to zero nbins longs
    movq    %r14, %rcx      # rcx = nbins (count)
    movq    %r15, %rdi      # rdi = hist
    xorl    %edx, %edx      # rdx = 0 (value to store)
    rep stosq               # zero out nbins longs

    # Main loop: for (i = 0; i < n; i++) hist[data[i]]++
    # %r12 = n
    # %r13 = data
    # %r15 = hist

    testq   %r12, %r12
    jle     .Ldone          # if n <= 0, skip

    xorl    %eax, %eax      # eax = i = 0

.Lloop:
    cmpq    %r12, %rax
    jge     .Ldone          # if i >= n, done

    # Load data[i]
    movq    (%r13,%rax,8), %rcx   # rcx = data[i]

    # hist[rcx]++
    # hist[rcx] is at hist + rcx*8
    # Load, increment, store
    addq    $1, (%r15,%rcx,8)    # hist[data[i]]++

    incq    %rax                  # i++
    jmp     .Lloop

.Ldone:
    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size histogram, .-histogram
