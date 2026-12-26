    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    leaq    (%rcx,%rdx,8), %rdx        # end pointer for keys
    .p2align 4
.Louter:
    movq    (%rcx), %rax               # key
    xorl    %r10d, %r10d               # base = 0
    movq    %rdi, %r11                 # len = n
    cmpq    $1, %r11
    jle     .Lfinal
    .p2align 4
.Linner:
    movq    %r11, %r9
    shrq    $1, %r9                    # half = len / 2
    leaq    (%r10,%r9), %rbx           # base + half
    cmpq    %rax, (%rsi,%rbx,8)        # sorted[base+half] < key ?
    cmovl   %rbx, %r10                 # base += half if so
    subq    %r9, %r11                  # len -= half
    cmpq    $1, %r11
    jg      .Linner
.Lfinal:
    xorl    %ebx, %ebx
    cmpq    %rax, (%rsi,%r10,8)        # sorted[base] < key ?
    setl    %bl
    addq    %rbx, %r10
    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jb      .Louter
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
