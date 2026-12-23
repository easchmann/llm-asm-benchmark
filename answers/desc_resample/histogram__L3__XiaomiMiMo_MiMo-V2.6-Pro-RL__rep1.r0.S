#
# histogram(long n, const long *data, long nbins, long *hist)
#
# SysV x86-64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# hist[b] = number of occurrences of value b in data[0..n-1]
#

    .section .note.GNU-stack,"",@progbits

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    pushq   %rbx            # callee-saved: will hold n
    pushq   %r12            # callee-saved: will hold data
    pushq   %r13            # callee-saved: will hold hist

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = data
    movq    %rcx, %r13      # r13 = hist

    # ------------------------------------------------------------
    # Zero the histogram:  rep stosq  stores rax (0) to rcx qwords
    # starting at rdi.
    # ------------------------------------------------------------
    movq    %rcx, %rdi      # rdi = histogram start
    movq    %rdx, %rcx      # rcx = nbins
    xorl    %eax, %eax      # rax = 0
    cld                     # forward direction (ABI guarantees DF=0)
    rep     stosq

    # ------------------------------------------------------------
    # Accumulation loop, unrolled by 4, driven by a down-counter.
    # ------------------------------------------------------------
    movq    %r12, %rsi      # rsi = current data pointer
    movq    %rbx, %rcx      # rcx = remaining element count

.Lloop:
    cmpq    $4, %rcx
    jb      .Ltail

    movq    (%rsi), %rax
    incq    (%r13,%rax,8)

    movq    8(%rsi), %rax
    incq    (%r13,%rax,8)

    movq    16(%rsi), %rax
    incq    (%r13,%rax,8)

    movq    24(%rsi), %rax
    incq    (%r13,%rax,8)

    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lloop

.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone

.Ltailloop:
    movq    (%rsi), %rax
    incq    (%r13,%rax,8)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltailloop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   histogram, .-histogram
