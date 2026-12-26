    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    leaq    (%rcx,%rdx,8), %rdx        # rdx = keys end
.Lkey_loop:
    movq    (%rcx), %r10               # key
    movq    %rsi, %r11                 # base
    movq    %rdi, %rax                 # len
    cmpq    $1, %rax
    jle     .Lfinish
    .p2align 4
.Linner:
    movq    %rax, %r9
    shrq    $1, %r9                    # half = len/2
    leaq    (%r11,%r9,8), %rbx         # base + half
    cmpq    %r10, (%rbx)               # base[half] < key ?
    cmovl   %rbx, %r11
    subq    %r9, %rax                  # len -= half
    cmpq    $1, %rax
    jg      .Linner
.Lfinish:
    xorl    %r9d, %r9d
    cmpq    %r10, (%r11)               # *base < key ?
    setl    %r9b
    subq    %rsi, %r11
    sarq    $3, %r11
    addq    %r9, %r11
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jb      .Lkey_loop
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
