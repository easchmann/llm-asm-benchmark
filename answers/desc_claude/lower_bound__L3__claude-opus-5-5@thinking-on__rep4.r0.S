    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    testq   %rdx, %rdx
    jle     .Lend
.Louter:
    movq    (%rcx), %r10        # key
    xorl    %eax, %eax          # base = 0
    movq    %rdi, %r11          # len = n
    cmpq    $1, %r11
    jbe     .Lfinal
.Linner:
    movq    %r11, %r9
    shrq    $1, %r9             # half = len / 2
    leaq    (%rax,%r9), %rbx    # mid = base + half
    cmpq    %r10, (%rsi,%rbx,8) # sorted[mid] vs key
    cmovlq  %rbx, %rax          # if sorted[mid] < key: base = mid
    subq    %r9, %r11           # len -= half
    cmpq    $1, %r11
    ja      .Linner
.Lfinal:
    xorl    %r9d, %r9d
    cmpq    %r10, (%rsi,%rax,8)
    setl    %r9b                # sorted[base] < key ? 1 : 0
    addq    %r9, %rax
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter
.Lend:
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
