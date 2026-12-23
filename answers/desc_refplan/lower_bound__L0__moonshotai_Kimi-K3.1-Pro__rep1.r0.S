    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone

.Lnext_key:
    movq    (%rcx), %r10          # r10 = keys[t]
    xorl    %r11d, %r11d          # lo = 0
    movq    %rdi, %rax            # hi = n

.Lsearch:
    cmpq    %rax, %r11
    jge     .Lstore_index         # stop when lo >= hi

    movq    %rax, %r9
    subq    %r11, %r9             # hi - lo
    shrq    $1, %r9
    addq    %r11, %r9             # mid = lo + (hi - lo) / 2

    # Compare the key with sorted[mid], using a signed comparison.
    cmpq    (%rsi,%r9,8), %r10
    jg      .Llo_after_mid        # sorted[mid] < key

    movq    %r9, %rax             # hi = mid
    jmp     .Lsearch

.Llo_after_mid:
    leaq    1(%r9), %r11          # lo = mid + 1
    jmp     .Lsearch

.Lstore_index:
    movq    %r11, (%r8)           # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lnext_key

.Ldone:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
