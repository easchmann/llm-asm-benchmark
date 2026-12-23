    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    movq    %rcx, %r8              # r8 = hist

    # ---- zero hist[0 .. nbins-1] ----
    xorl    %eax, %eax
    movq    %rdx, %r9              # r9 = nbins remaining
    movq    %r8, %r10              # r10 = cursor

    cmpq    $4, %r9
    jb      .Lzero_tail
    pxor    %xmm0, %xmm0
.Lzero_loop:
    movups  %xmm0, (%r10)
    movups  %xmm0, 16(%r10)
    addq    $32, %r10
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lzero_loop
.Lzero_tail:
    testq   %r9, %r9
    je      .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%r10)
    addq    $8, %r10
    decq    %r9
    jne     .Lzero_tail_loop
.Lzero_done:

    testq   %rdi, %rdi
    jle     .Ldone

    # ---- main accumulation loop, 4-way unrolled scalar ----
    # Using separate increments; handle the read-after-write hazard by
    # simple sequential increments (correct regardless of duplicates).
    movq    %rdi, %r9              # r9 = n remaining
    xorl    %r11d, %r11d           # index

    cmpq    $4, %r9
    jb      .Lmain_tail

.Lmain_loop:
    movq    (%rsi,%r11,8), %rax
    movq    8(%rsi,%r11,8), %rbx
    movq    16(%rsi,%r11,8), %rbp
    movq    24(%rsi,%r11,8), %r12

    incq    (%r8,%rax,8)
    incq    (%r8,%rbx,8)
    incq    (%r8,%rbp,8)
    incq    (%r8,%r12,8)

    addq    $4, %r11
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lmain_loop

.Lmain_tail:
    testq   %r9, %r9
    je      .Ldone
.Lmain_tail_loop:
    movq    (%rsi,%r11,8), %rax
    incq    (%r8,%rax,8)
    incq    %r11
    decq    %r9
    jne     .Lmain_tail_loop

.Ldone:
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
