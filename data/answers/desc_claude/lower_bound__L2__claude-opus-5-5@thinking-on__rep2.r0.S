    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    pushq   %r12
    testq   %rdx, %rdx
    jle     .Ldone
.Louter:
    movq    (%rcx), %r9          # key
    xorl    %r10d, %r10d         # base = 0
    movq    %rdi, %r11           # len = n
    cmpq    $1, %r11
    jbe     .Lfinal
.Linner:
    movq    %r11, %rax
    shrq    $1, %rax             # half = len / 2
    leaq    (%r10,%rax), %rbx    # base + half
    movq    -8(%rsi,%rbx,8), %r12  # sorted[base + half - 1]
    cmpq    %r9, %r12
    cmovlq  %rbx, %r10           # if sorted[...] < key: base += half
    subq    %rax, %r11           # len -= half
    cmpq    $1, %r11
    ja      .Linner
.Lfinal:
    xorl    %eax, %eax
    cmpq    %r9, (%rsi,%r10,8)
    setl    %al                  # sorted[base] < key
    addq    %r10, %rax
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter
.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
