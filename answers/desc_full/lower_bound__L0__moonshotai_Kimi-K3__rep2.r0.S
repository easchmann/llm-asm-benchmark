    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    leaq    (%rcx,%rdx,8), %rdx     # rdx = one past the last key
    cmpq    %rdx, %rcx
    jae     .Ldone                  # nothing to do if q <= 0
.Louter:
    movq    (%rcx), %r9             # r9  = keys[t]
    addq    $8, %rcx
    xorl    %eax, %eax              # rax = lo = 0
    movq    %rdi, %r11              # r11 = hi = n
    jmp     .Lcheck
    .p2align 4
.Lloop:
    movq    %r11, %r10
    subq    %rax, %r10              # hi - lo
    shrq    $1, %r10
    addq    %rax, %r10              # mid = lo + (hi - lo) / 2
    leaq    1(%r10), %rbx           # mid + 1
    cmpq    %r9, (%rsi,%r10,8)      # sorted[mid] vs key
    cmovlq  %rbx, %rax              # if (sorted[mid] < key) lo = mid + 1
    cmovgeq %r10, %r11              # else                    hi = mid
.Lcheck:
    cmpq    %r11, %rax              # lo < hi ?
    jb      .Lloop
    movq    %rax, (%r8)             # idx[t] = lo
    addq    $8, %r8
    cmpq    %rdx, %rcx
    jb      .Louter
.Ldone:
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
