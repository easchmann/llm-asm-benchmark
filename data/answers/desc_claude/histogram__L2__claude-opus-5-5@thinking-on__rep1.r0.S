    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    movq    %rdi, %r8           # r8 = n
    movq    %rcx, %r9           # r9 = hist

    # zero hist[0..nbins-1]
    movq    %rcx, %rdi          # destination = hist
    movq    %rdx, %rcx          # count = nbins
    xorl    %eax, %eax
    cld
    rep stosq

    # count occurrences
    xorl    %ecx, %ecx          # i = 0
    movq    %r8, %rdx
    andq    $-2, %rdx           # rdx = n rounded down to even
    jz      .Ltail

.Lloop2:
    movq    (%rsi,%rcx,8), %rax
    movq    8(%rsi,%rcx,8), %r10
    incq    (%r9,%rax,8)
    incq    (%r9,%r10,8)
    addq    $2, %rcx
    cmpq    %rdx, %rcx
    jb      .Lloop2

.Ltail:
    cmpq    %r8, %rcx
    jae     .Ldone
    movq    (%rsi,%rcx,8), %rax
    incq    (%r9,%rax,8)

.Ldone:
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
