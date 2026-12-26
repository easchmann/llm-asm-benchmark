    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx

.Louter:
    decq    %rdx                    # t = q-1 down to 0
    movq    (%rcx,%rdx,8), %r10     # key = keys[t]
    xorl    %eax, %eax              # base = 0
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jle     .Lfinal

.Linner:
    movq    %r11, %r9
    shrq    $1, %r9                 # half = len / 2
    leaq    (%rax,%r9), %rbx        # cand = base + half
    cmpq    %r10, -8(%rsi,%rbx,8)   # sorted[cand-1] < key ?
    cmovlq  %rbx, %rax              # if so, base = cand
    subq    %r9, %r11               # len -= half
    cmpq    $1, %r11
    jg      .Linner

.Lfinal:
    leaq    1(%rax), %rbx
    cmpq    %r10, (%rsi,%rax,8)     # sorted[base] < key ?
    cmovlq  %rbx, %rax              # if so, base += 1
    movq    %rax, (%r8,%rdx,8)      # idx[t] = base

    testq   %rdx, %rdx
    jnz     .Louter

    popq    %rbx
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
