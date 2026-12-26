/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 calling convention:
 *   rdi = n
 *   rsi = sorted (non-decreasing, may repeat)
 *   rdx = q
 *   rcx = keys
 *   r8  = idx (output)
 *
 * For each key, binary-search for the first index whose element is
 * not smaller than the key; store n if no such element exists.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    push    %r12                        /* callee-saved, used for 'hi'      */

    xor     %r9, %r9                    /* i = 0                            */
    test    %rdx, %rdx
    jle     .Ldone                      /* q <= 0: nothing to do            */

.Lquery_loop:
    mov     (%rcx,%r9,8), %r10          /* key = keys[i]                    */
    xor     %r11, %r11                  /* lo = 0                           */
    mov     %rdi, %r12                  /* hi = n                           */

.Lsearch_loop:
    cmp     %r11, %r12                  /* hi - lo                          */
    jle     .Lstore                     /* if hi <= lo, search finished     */
    lea     (%r11,%r12), %rax
    sar     $1, %rax                    /* mid = (lo + hi) / 2              */

    cmp     %r10, (%rsi,%rax,8)         /* sorted[mid] - key                */
    jge     .Ltaken_hi                  /* sorted[mid] >= key               */

    lea     1(%rax), %r11               /* sorted[mid] < key: lo = mid + 1  */
    jmp     .Lsearch_loop
.Ltaken_hi:
    mov     %rax, %r12                  /* hi = mid                         */
    jmp     .Lsearch_loop

.Lstore:
    mov     %r11, (%r8,%r9,8)           /* idx[i] = lo                      */
    inc     %r9
    cmp     %rdx, %r9
    jl      .Lquery_loop

.Ldone:
    pop     %r12
    ret

    .size   lower_bound, . - lower_bound
