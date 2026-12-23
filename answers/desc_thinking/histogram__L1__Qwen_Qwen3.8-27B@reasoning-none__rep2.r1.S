    .text
    .globl histogram
    .type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers for convenience
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # Zero out hist array: nbins elements, each 8 bytes
    # Use a simple loop to zero each element
    xorl    %eax, %eax
    xorl    %ebx, %ebx          # ebx = 0, loop counter

zero_loop:
    cmpq    %r14, %rbx
    jge     count_loop
    movq    $0, (%r15,%rbx,8)
    incq    %rbx
    jmp     zero_loop

    # Now count: for each i from 0 to n-1, hist[data[i]] += 1
count_loop:
    cmpq    %r12, %rbx          # compare i (rbx) with n (r12)
    jge     done

    # Load data[i]
    movq    (%r13,%rbx,8), %rax   # rax = data[i], which is a bin index (0 to nbins-1)

    # Now we need to increment hist[data[i]]
    # hist is at r15, element size is 8 bytes
    # So we want to do: hist[rax] += 1
    # Address: r15 + rax*8
    movq    (%r15,%rax,8), %rdx
    addq    $1, %rdx
    movq    %rdx, (%r15,%rax,8)

    incq    %rbx
    jmp     count_loop

done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size histogram, .-histogram
