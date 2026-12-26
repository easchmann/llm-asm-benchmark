    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    leaq    (%rcx,%rdx,8), %rdx        # rdx = end of keys
.Lquery:
    movq    (%rcx), %rax               # key
    movq    %rsi, %r10                 # base pointer
    movq    %rdi, %r11                 # len
    cmpq    $1, %r11
    jbe     .Lfinish
.Lloop:
    movq    %r11, %r9
    shrq    $1, %r9                    # half = len / 2
    leaq    (%r10,%r9,8), %rbx         # base + half
    cmpq    %rax, (%rbx)               # base[half] - key
    cmovlq  %rbx, %r10                 # if base[half] < key: base += half
    subq    %r9, %r11                  # len -= half
    cmpq    $1, %r11
    ja      .Lloop
.Lfinish:
    movq    %r10, %rbx
    subq    %rsi, %rbx
    sarq    $3, %rbx                   # base index
    xorl    %r9d, %r9d
    cmpq    %rax, (%r10)
    setl    %r9b                       # (*base < key)
    addq    %rbx, %r9
    movq    %r9, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jb      .Lquery
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
