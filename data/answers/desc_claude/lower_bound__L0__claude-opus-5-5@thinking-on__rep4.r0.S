    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    testq   %rdx, %rdx
    jle     .Ldone
.Louter:
    movq    (%rcx), %rax            # key
    xorl    %r10d, %r10d            # lo = 0
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jbe     .Lfinal
    .p2align 4
.Linner:
    movq    %r11, %r9
    shrq    $1, %r9                 # half = len/2
    leaq    (%r10,%r9), %rbx        # lo + half
    cmpq    -8(%rsi,%rbx,8), %rax   # key vs sorted[lo+half-1]
    cmovgq  %rbx, %r10              # if sorted[..] < key: lo += half
    subq    %r9, %r11               # len -= half
    cmpq    $1, %r11
    ja      .Linner
.Lfinal:
    leaq    1(%r10), %rbx
    cmpq    (%rsi,%r10,8), %rax     # key vs sorted[lo]
    cmovgq  %rbx, %r10              # if sorted[lo] < key: lo++
    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter
.Ldone:
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
