/*
 * lower_bound - binary search for first element not less than key
 * 
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 * 
 * System V AMD64 calling convention:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 */
.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    /* Preserve n in a callee-saved register because rdi is needed as a temporary */
    pushq   %r12
    movq    %rdi, %r12        /* r12 = n */

    /* rdx = q (number of keys) */
    testq   %rdx, %rdx
    jz      .Lreturn          /* q >= 1 per spec, but be safe */

.Louter_loop:
    /* Load current key */
    movq    (%rcx), %r10      /* r10 = keys[t] */

    /* Initialize binary search: lo = 0, hi = n */
    xorq    %r11, %r11        /* r11 = lo = 0 */
    movq    %r12, %rax        /* rax = hi = n */

.Linner_loop:
    /* while (lo < hi) */
    cmpq    %r11, %rax
    jle     .Linner_done      /* if lo >= hi, exit */

    /* mid = lo + (hi - lo) / 2 */
    movq    %rax, %r9         /* r9 = hi */
    subq    %r11, %r9         /* r9 = hi - lo */
    sarq    $1, %r9           /* r9 = (hi - lo) / 2 (arithmetic shift, hi>=lo>=0) */
    addq    %r11, %r9         /* r9 = mid */

    /* Load sorted[mid] into rdi (now free) */
    movq    (%rsi,%r9,8), %rdi    /* rdi = sorted[mid] */

    /* if (sorted[mid] < key) lo = mid + 1; else hi = mid; */
    cmpq    %r10, %rdi            /* compare sorted[mid] with key (signed) */
    jl      .Lless                /* if sorted[mid] < key */

    /* else branch: hi = mid */
    movq    %r9, %rax
    jmp     .Linner_loop

.Lless:
    /* lo = mid + 1 */
    leaq    1(%r9), %r11
    jmp     .Linner_loop

.Linner_done:
    /* Store result lo (r11) to idx[t] */
    movq    %r11, (%r8)

    /* Advance to next key */
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter_loop

.Lreturn:
    popq    %r12
    ret

.size lower_bound, .-lower_bound
