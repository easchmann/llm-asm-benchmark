    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
.Lnext_key:
    movq    (%rcx), %r10            # r10 = current key
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # hi = n

.Lsearch:
    cmpq    %rax, %r11
    jae     .Lstore                 # stop when lo >= hi

    movq    %r11, %r9
    addq    %rax, %r9
    shrq    %r9                     # mid = (lo + hi) >> 1

    cmpq    %r10, (%rsi,%r9,8)
    jge     .Lmove_hi               # signed: sorted[mid] >= key

    leaq    1(%r9), %r11            # sorted[mid] < key: lo = mid + 1
    jmp     .Lsearch

.Lmove_hi:
    movq    %r9, %rax               # hi = mid
    jmp     .Lsearch

.Lstore:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lnext_key

    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
