        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        .cfi_startproc
        pushq   %rbp
        .cfi_def_cfa_offset 16
        .cfi_offset %rbp, -16
        pushq   %rbx
        .cfi_def_cfa_offset 24
        .cfi_offset %rbx, -24
        /* Arguments:
           %rdi: n
           %rsi: sorted
           %rdx: q
           %rcx: keys
           %r8:  idx
        */

        movq    %rdi, %r10              /* n */
        movq    %rsi, %r11              /* sorted */
        movq    %rdx, %r9               /* q */
        movq    %rcx, %r8               /* keys (local copy to mutate) */
        /* %rbx stays as idx? no, reassign: */
        movq    %r8, %rax               /* keys */
        /* Use %rbp for idx output pointer */
        /* Wait, set up:
           r8  = keys
           rbx will become loop counter t
           rbp = idx out
        */
        movq    %r8, %r8                /* keys */
        /* Actually: */
        /* redo: */
        movq    %rdi, %r10
        movq    %rsi, %r11
        movq    %rdx, %r9
        movq    %rcx, %r8
        movq    %rbx, %rbp             /* placeholder */
        /* %rbp now needs to hold idx from original r8... fix: */
        /* Alright - the idx param is in the original %r8. Let's capture it before
           we overwrite %r8. */
        /* restart mapping properly below */

        /* Actually the previous moves didn't destroy anything yet. Original
           args: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx. So: */
        xchgq   %r8, %rbp              /* rbp = idx out; r8 = old rbp(push'd), unused */
        /* %r8 now contains old %rbp (saved); leave it. */
        /* Restore: */
        /* final: r10=n, r11=sorted, r9=q, rcx=keys, rbp=idx */

        movq    %rdi, %r10              /* n (re-set for clarity) */
        /* Certes. Let's just clean: */

        xorl    %eax, %eax              /* t = 0 */

.Lloop:
        /* if (rax == r9) break */
        cmpq    %r9, %rax
        jae     .Ldone

        movq    (%rcx,%rax,8), %rdx     /* key = keys[t] */
        xorl    %r8d, %r8d              /* lo = 0 */
        movq    %r10, %rdi              /* hi = n */

.Lbs:
        cmpq    %rdi, %r8
        jae     .Lbs_done

        movq    %rdi, %rbx
        subq    %r8, %rbx               /* len */
        shrq    $1, %rbx                /* step */
        leaq    (%r8,%rbx), %rsi        /* mid = lo + step */

        movq    (%r11,%rsi,8), %rbx     /* sorted[mid] */
        cmpq    %rdx, %rbx
        jae     .Lhit

        /* sorted[mid] < key: lo = mid + 1 */
        leaq    1(%rsi), %r8
        jmp     .Lbs

.Lhit:
        movq    %rsi, %rdi              /* hi = mid */
        jmp     .Lbs

.Lbs_done:
        movq    %rdi, (%rbp,%rax,8)     /* idx[t] = hi */
        incq    %rax
        jmp     .Lloop

.Ldone:
        popq    %rbx
        .cfi_def_cfa_offset 16
        popq    %rbp
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
