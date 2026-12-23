        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4, 0x90

/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * SysV args:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Register allocation:
 *   rdi  = n                (kept for the whole call)
 *   rdx  = sorted base      (kept for the whole call)
 *   rsi  = &keys[t]         (walking)
 *   r9   = keys end         (one past the last key)
 *   r8   = &idx[t]          (walking)
 *   r11  = keys[t]
 *   rax  = lo  / result
 *   r10  = hi
 *   rcx  = mid / scratch
 *
 * No callee-saved registers and no calls are used, so nothing to save/restore.
 */
lower_bound:
        leaq    (%rcx,%rdx,8), %r9      /* r9  = keys + q   (end pointer) */
        movq    %rsi, %rdx              /* rdx = sorted base              */
        movq    %rcx, %rsi              /* rsi = keys pointer (walking)   */

        .p2align 4, 0x90

.Lquery:                                /* q >= 1, so a do-while is safe */
        movq    (%rsi), %r11            /* r11 = keys[t]     */
        addq    $8, %rsi
        xorl    %eax, %eax              /* lo  = 0           */
        movq    %rdi, %r10              /* hi  = n           */

        .p2align 4, 0x90

/* Branchless search: both bound updates use conditional moves, so there is no
 * data-dependent branch in this loop.  Each iteration does one in-bounds load
 * (lo <= mid < hi <= n is the invariant).
 *
 *   mid = (lo + hi) / 2
 *   col sorted[mid] >= key  hi = mid
 *   col sorted[mid] <  key  lo = mid + 1
 */
.Lsearch:
        cmpq    %r10, %rax              /* lo ? hi                       */
        jae     .Lstore                 /* lo >= hi -> done for this key */
        leaq    (%rax,%r10), %rcx       /* lo + hi                       */
        shrq    $1, %rcx                /* mid = (lo + hi) / 2           */
        cmpq    %r11, (%rdx,%rcx,8)     /* sorted[mid] - key             */
        cmovge  %rcx, %r10              /* >= key -> hi = mid            */
        leaq    1(%rcx), %rcx           /* mid + 1 (lea keeps the flags) */
        cmovl   %rcx, %rax              /* <  key -> lo = mid + 1        */
        jmp     .Lsearch

        .p2align 4, 0x90

.Lstore:
        movq    %rax, (%r8)             /* idx[t] = lo                   */
        addq    $8, %r8
        cmpq    %r9, %rsi               /* all keys processed?           */
        jb      .Lquery

        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
