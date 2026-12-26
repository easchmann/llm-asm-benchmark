    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    leaq    (%rcx,%rdx,8), %rdx        # rdx = end of keys
.Louter:
    movq    (%rcx), %rax               # key
    xorl    %r9d, %r9d                 # base = 0
    movq    %rdi, %r10                 # len = n
    cmpq    $1, %r10
    jle     .Lfinal
    .p2align 4
.Linner:
    movq    %r10, %r11
    shrq    $1, %r11                   # half = len / 2
    leaq    (%r9,%r11), %rbx           # mid = base + half
    cmpq    %rax, (%rsi,%rbx,8)        # sorted[mid] - key
    cmovlq  %rbx, %r9                  # if sorted[mid] < key: base = mid
    subq    %r11, %r10                 # len -= half
    cmpq    $1, %r10
    jg      .Linner
.Lfinal:
    xorl    %ebx, %ebx
    cmpq    %rax, (%rsi,%r9,8)
    setl    %bl                        # sorted[base] < key
    addq    %rbx, %r9
    movq    %r9, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jb      .Louter
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
