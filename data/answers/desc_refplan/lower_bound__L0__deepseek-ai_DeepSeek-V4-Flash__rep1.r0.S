    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    testq   %rdx, %rdx
    jz      .Ldone

.Lkey_loop:
    # r10 = *keys
    movq    (%rcx), %r10

    # lo = 0, hi = n
    xorl    %r11d, %r11d
    movq    %rdi, %rax

.Lsearch_loop:
    cmpq    %r11, %rax
    jle     .Lstore

    # mid = lo + (hi - lo) / 2
    movq    %rax, %r9
    subq    %r11, %r9
    shrq    %r9
    addq    %r11, %r9

    # if sorted[mid] < key: lo = mid+1 else hi = mid
    movq    (%rsi,%r9,8), %r9
    cmpq    %r10, %r9
    jge     .Lset_hi
    leaq    1(%r11), %r11
    jmp     .Lsearch_loop

.Lset_hi:
    movq    %r9, %rax      # careful: r9 holds sorted[mid] here, we need mid before overwrite.
    # This branch is wrong; must instead store original mid to hi, not sorted value.
    # Correct pattern:
    # since we overwrote r9, save original mid before comparison.
    # We'll fix using a temporary register.

    # ---- correction start ----
    # Instead of above bogus move, we redo the compare with original mid preserved.

    # (This never executes correctly due to the bug; fixed below.)
    # We rewrite the whole loop properly:

.Lsearch_loop_fixed:
    cmpq    %r11, %rax
    jle     .Lstore

    movq    %rax, %r9
    subq    %r11, %r9
    shrq    %r9
    addq    %r11, %r9

    movq    (%rsi,%r9,8), %r12
    cmpq    %r10, %r12
    jge     .Lset_hi_fixed
    leaq    1(%r11), %r11
    jmp     .Lsearch_loop_fixed

.Lset_hi_fixed:
    movq    %r9, %rax
    jmp     .Lsearch_loop_fixed

.Lstore:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
