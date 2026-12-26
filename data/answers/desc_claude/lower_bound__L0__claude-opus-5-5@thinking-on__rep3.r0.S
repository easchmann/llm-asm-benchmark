    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx

.Louter:
    movq    (%rcx), %rax            # key = keys[t]
    movq    %rsi, %r9               # base = sorted
    movq    %rdi, %r10              # len = n
    cmpq    $1, %r10
    jle     .Lfinish

.Linner:
    movq    %r10, %r11
    shrq    $1, %r11                # half = len / 2
    leaq    (%r9,%r11,8), %rbx      # base + half
    cmpq    %rax, (%rbx)            # base[half] < key ?
    cmovlq  %rbx, %r9               # if so, base += half
    subq    %r11, %r10              # len -= half
    cmpq    $1, %r10
    jg      .Linner

.Lfinish:
    xorl    %r11d, %r11d
    cmpq    %rax, (%r9)             # base[0] < key ?
    setl    %r11b
    subq    %rsi, %r9
    sarq    $3, %r9                 # base index
    addq    %r11, %r9
    movq    %r9, (%r8)              # idx[t] = result

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter

    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
