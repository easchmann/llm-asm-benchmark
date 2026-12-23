    .text
    .globl  histogram
    .type   histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    movq    %rdi, %r8           # r8 = n
    movq    %rcx, %r9           # r9 = hist

    # zero hist[0..nbins-1]  (DF is clear per ABI)
    movq    %rcx, %rdi          # dest
    movq    %rdx, %rcx          # count
    xorl    %eax, %eax
    rep stosq

    # counting
    xorl    %eax, %eax          # i = 0
    movq    %r8, %r10
    andq    $-4, %r10           # n rounded down to multiple of 4
    jz      .Ltail

.Lloop4:
    movq    (%rsi,%rax,8), %rdx
    movq    8(%rsi,%rax,8), %rcx
    movq    16(%rsi,%rax,8), %rdi
    movq    24(%rsi,%rax,8), %r11
    incq    (%r9,%rdx,8)
    incq    (%r9,%rcx,8)
    incq    (%r9,%rdi,8)
    incq    (%r9,%r11,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %r8, %rax
    jae     .Ldone
.Lloop1:
    movq    (%rsi,%rax,8), %rdx
    incq    (%r9,%rdx,8)
    incq    %rax
    cmpq    %r8, %rax
    jb      .Lloop1

.Ldone:
    ret
    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
