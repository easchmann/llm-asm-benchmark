.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Arguments per System V AMD64 ABI:
     *   %rdi = n
     *   %rsi = sorted
     *   %rdx = q
     *   %rcx = keys
     *   %r8  = idx
     */

    movq    %rdx, %r9         /* %r9 = q (remaining keys) */
    testq   %r9, %r9
    jz      .Lreturn

.Louter_loop:
    movq    (%rcx), %r10      /* %r10 = current key */
    xorq    %r11, %r11        /* %r11 = lo = 0 */
    movq    %rdi, %rax        /* %rax = hi = n */

.Linner_loop:
    cmpq    %r11, %rax        /* while (lo < hi) -> exit if hi <= lo */
    jle     .Lstore_result    /* if (hi <= lo) break */

    movq    %rax, %rdx        /* %rdx = hi */
    subq    %r11, %rdx        /* %rdx = hi - lo */
    sarq    $1, %rdx          /* %rdx = (hi - lo) / 2 */
    addq    %r11, %rdx        /* %rdx = mid = lo + (hi - lo)/2 */

    cmpq    %r10, (%rsi,%rdx,8)  /* compare key with sorted[mid] */
    jl      .Lmove_lo         /* if (sorted[mid] < key) goto move_lo */

    /* else hi = mid */
    movq    %rdx, %rax
    jmp     .Linner_loop

.Lmove_lo:
    /* lo = mid + 1 */
    leaq    1(%rdx), %r11
    jmp     .Linner_loop

.Lstore_result:
    movq    %r11, (%r8)       /* idx[t] = lo */

    addq    $8, %rcx          /* advance keys pointer */
    addq    $8, %r8           /* advance idx pointer */
    decq    %r9               /* decrement remaining keys */
    jnz     .Louter_loop

.Lreturn:
    ret
.size lower_bound, .-lower_bound
