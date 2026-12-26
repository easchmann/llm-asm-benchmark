    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdx, %r9              # remaining query count
    testq   %r9, %r9
    je      .Lreturn

.Lnext_query:
    movq    (%rcx), %r10           # current key
    xorl    %r11d, %r11d           # lo = 0
    movq    %rdi, %rax             # hi = n

.Lsearch:
    cmpq    %rax, %r11
    jae     .Lstore_result         # lo == hi

    # mid = lo + (hi - lo) / 2
    movq    %rax, %rdx
    subq    %r11, %rdx
    shrq    $1, %rdx
    addq    %r11, %rdx

    # If sorted[mid] >= key, search [lo, mid);
    # otherwise, search [mid + 1, hi).
    cmpq    %r10, (%rsi,%rdx,8)
    jge     .Lsearch_left

    leaq    1(%rdx), %r11
    jmp     .Lsearch

.Lsearch_left:
    movq    %rdx, %rax
    jmp     .Lsearch

.Lstore_result:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jne     .Lnext_query

.Lreturn:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
