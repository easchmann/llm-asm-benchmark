    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    testq   %rdx, %rdx
    jle     .Lret
.Lnext_key:
    movq    (%rcx), %r10        /* r10 = key */
    xorl    %r11d, %r11d        /* r11 = lo = 0 */
    movq    %rdi, %rax          /* rax = hi = n */
.Lloop:
    cmpq    %rax, %r11          /* lo - hi */
    jge     .Lfound             /* exit when lo >= hi */
    leaq    (%r11,%rax), %r9
    shrq    $1, %r9             /* r9 = mid = (lo + hi) >> 1 */
    cmpq    %r10, (%rsi,%r9,8)  /* sorted[mid] - key */
    jl      .Lright             /* sorted[mid] < key (signed) */
    movq    %r9, %rax           /* hi = mid */
    jmp     .Lloop
.Lright:
    leaq    1(%r9), %r11        /* lo = mid + 1 */
    jmp     .Lloop
.Lfound:
    movq    %r11, (%r8)         /* idx[t] = lo */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Lnext_key
.Lret:
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
