.globl lower_bound
lower_bound:
    testq   %rdx, %rdx
    jz      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10          # load current key
    xorl    %r11d, %r11d          # lo = 0
    movq    %rdi, %rax            # hi = n

.Lsearch_loop:
    cmpq    %r11, %rax
    jbe     .Lstore_lo            # lo >= hi → done

    leaq    (%r11, %rax), %r9
    shrq    $1, %r9               # mid = (lo + hi) >> 1

    movq    (%rsi, %r9, 8), %r9   # sorted[mid]
    cmpq    %r10, %r9
    jge     .Lset_hi              # if sorted[mid] >= key → hi = mid
    leaq    1(%r9), %r11          # else lo = mid + 1  (reuse r9 as temp)
    jmp     .Lsearch_loop

.Lset_hi:
    movq    %r9, %rax
    jmp     .Lsearch_loop

.Lstore_lo:
    movq    %r11, (%r8)           # store result
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    ret
