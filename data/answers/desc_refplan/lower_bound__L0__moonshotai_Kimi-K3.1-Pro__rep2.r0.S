    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    je      .Ldone

.Lnext_key:
    movq    (%rcx), %r10          # r10 = keys[t]
    xorl    %r11d, %r11d          # lo = 0
    movq    %rdi, %rax            # hi = n

.Lsearch:
    cmpq    %rax, %r11
    jge     .Lstore               # finished when lo >= hi

    movq    %rax, %r9
    subq    %r11, %r9             # hi - lo (nonnegative)
    shrq    $1, %r9
    addq    %r11, %r9             # mid = lo + (hi - lo) / 2

    cmpq    %r10, (%rsi,%r9,8)
    jl      .Lless_than_key       # signed: sorted[mid] < key

    movq    %r9, %rax             # hi = mid
    jmp     .Lsearch

.Lless_than_key:
    leaq    1(%r9), %r11          # lo = mid + 1
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)           # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Lnext_key

.Ldone:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
