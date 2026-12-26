    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    pushq   %r12
    xorl    %r9d, %r9d              # t = 0
.Louter:
    movq    (%rcx,%r9,8), %rax      # key = keys[t]
    xorl    %r10d, %r10d            # lo = 0
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jbe     .Ldone
.Linner:
    movq    %r11, %r12
    shrq    $1, %r12                # half = len / 2
    leaq    (%r10,%r12), %rbx       # lo + half
    cmpq    %rax, -8(%rsi,%rbx,8)   # sorted[lo+half-1] vs key
    cmovlq  %rbx, %r10              # if sorted[lo+half-1] < key: lo += half
    subq    %r12, %r11              # len -= half
    cmpq    $1, %r11
    ja      .Linner
.Ldone:
    xorl    %ebx, %ebx
    cmpq    %rax, (%rsi,%r10,8)     # sorted[lo] vs key
    setl    %bl
    addq    %rbx, %r10              # lo += (sorted[lo] < key)
    movq    %r10, (%r8,%r9,8)       # idx[t] = lo
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Louter
    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
