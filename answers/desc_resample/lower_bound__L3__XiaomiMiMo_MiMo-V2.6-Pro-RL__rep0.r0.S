/*
 * lower_bound(long n, const long *sorted, long q,
 *             const long *keys, long *idx)
 *
 * For each i in [0,q): idx[i] = first j with sorted[j] >= keys[i] (or n).
 *
 * Per key (registers r9 = key, r10 = base, rax = len, rcx = half):
 *
 *     base = sorted; len = n;            // answer lies in [base, base+len)
 *     while (len > 1) {
 *         long half = len >> 1;
 *         if (base[half - 1] < key) base += half;
 *         len -= half;
 *     }
 *     idx[i] = base - sorted + (base[0] < key);
 *
 * Both updates are branchless (cmov), so the only branch in the inner loop
 * is the loop condition itself.
 */

        .text
        .p2align 4
        .globl lower_bound
        .type lower_bound, @function
lower_bound:
        /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
        push    %rbx
        push    %r12

        mov     %rdi, %rbx              /* rbx = n */
        mov     %rcx, %r11              /* r11 = keys cursor */
        lea     (%rcx,%rdx,8), %r12     /* r12 = keys + q (end) */
        jmp     .Lcheck

        .p2align 4
.Lkey:
        mov     (%r11), %r9             /* r9 = current key */
        add     $8, %r11

        mov     %rbx, %rax              /* rax = len = n */
        mov     %rsi, %r10              /* r10 = base = sorted */
        cmp     $1, %rax
        jbe     .Ltail                  /* len == 1: nothing to search */

        .p2align 4
.Lloop:
        mov     %rax, %rcx              /* rcx = len */
        shr     %rcx                    /* rcx = half = len / 2 */
        cmp     %r9, -8(%r10,%rcx,8)    /* base[half-1] - key */
        lea     (%r10,%rcx,8), %rdi     /* rdi = base + half */
        cmovl   %rdi, %r10              /* base += (base[half-1] < key) * half */
        sub     %rcx, %rax              /* len -= half */
        cmp     $1, %rax
        ja      .Lloop

.Ltail:
        lea     8(%r10), %rdx           /* candidate for base + 1 */
        cmp     %r9, (%r10)             /* base[0] - key */
        cmovl   %rdx, %r10              /* +1 if base[0] < key */
        sub     %rsi, %r10              /* byte offset of base */
        shr     $3, %r10                /* convert to element index */
        mov     %r10, (%r8)             /* idx[i] = result */
        add     $8, %r8

.Lcheck:
        cmp     %r12, %r11              /* while (keys < keys + q) */
        jb      .Lkey

        pop     %r12
        pop     %rbx
        ret
        .size lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
