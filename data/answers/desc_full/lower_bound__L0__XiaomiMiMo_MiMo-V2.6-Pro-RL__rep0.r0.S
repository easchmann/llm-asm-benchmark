        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .align  16
lower_bound:
        .cfi_startproc

        /*
         * System V args:  rdi = n, rsi = sorted, rdx = q,
         *                 rcx = keys, r8 = idx
         *
         * Register allocation:
         *   rdi  = n                     (constant for the whole call)
         *   rsi  = sorted base           (constant for the whole call)
         *   r12  = one past the last key (constant for the whole call)
         *   rcx  = keys pointer          (advanced by 8 each query)
         *   r8   = idx pointer           (advanced by 8 each query)
         *   rax  = current key
         *   r10  = lo, rdx = hi
         *   r9   = mid, r11 = mid + 1 (scratch)
         *
         * All data-dependent choices inside the binary search are done with
         * cmov, so the only branches in the hot loop are a backward taken jump
         * (well predicted) and the per-query loop dispatch.
         */
        pushq   %r12
        .cfi_def_cfa_offset 16
        .cfi_offset 12, -16

        leaq    (%rcx,%rdx,8), %r12        /* r12 = keys + q */

.Lkey_loop:
        cmpq    %r12, %rcx
        jae     .Ldone                     /* no queries left (also covers q == 0) */

        movq    (%rcx), %rax               /* key = keys[t] */
        xorl    %r10d, %r10d               /* lo = 0 */
        movq    %rdi, %rdx                 /* hi = n */

        /* while (lo < hi); body executes at least once since n >= 1     */
.Lsearch:
        movq    %rdx, %r9                  /* hi - lo                       */
        subq    %r10, %r9
        shrq    %r9                        /* half = (hi - lo) / 2          */
        addq    %r10, %r9                  /* mid  = lo + half              */
        cmpq    %rax, (%rsi,%r9,8)         /* flags = sorted[mid] - key     */
        leaq    1(%r9), %r11               /* mid + 1                       */
        cmovl   %r11, %r10                 /* if (sorted[mid] < key) lo = mid+1 */
        cmovge  %r9,  %rdx                 /* else                          hi = mid  */
        cmpq    %rdx, %r10                 /* lo < hi ?                     */
        jl      .Lsearch

        movq    %r10, (%r8)                /* idx[t] = lo */
        addq    $8, %rcx
        addq    $8, %r8
        jmp     .Lkey_loop

.Ldone:
        popq    %r12
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
