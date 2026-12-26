        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        .cfi_startproc
        /* Arguments:
           %rdi: n
           %rsi: sorted
           %rdx: q
           %rcx: keys
           %r8:  idx
        */

        /* callee-saved used: rbx, r12, r13, r14, r15 */
        pushq   %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset %rbx, -16
        pushq   %r12
        .cfi_def_cfa_offset 24
        .cfi_offset %r12, -24
        pushq   %r13
        .cfi_def_cfa_offset 32
        .cfi_offset %r13, -32
        pushq   %r14
        .cfi_def_cfa_offset 40
        .cfi_offset %r14, -40
        pushq   %r15
        .cfi_def_cfa_offset 48
        .cfi_offset %r15, -48

        movq    %rdi, %r13              /* n */
        movq    %rsi, %r12              /* sorted */
        movq    %rdx, %r15              /* q */
        movq    %rcx, %r14              /* keys */
        movq    %r8,  %rbx              /* idx */

        /* t = 0 */
        xorq    %r10, %r10

.Lloop_q:
        /* r11 = keys[t] */
        movq    (%r14,%r10,8), %r11

        /* lo = 0 ; hi = n */
        xorq    %r9, %r9                /* lo */
        movq    %r13, %rax              /* hi */
        /* best = n initially (used as the answer when nothing is found) */
        movq    %r13, %rbp              /* we will store best = n in rbp? No: use r8 for best. */
        movq    %r13, %r8               /* best = n */

.Lbs_check:
        cmpq    %rax, %r9
        jge     .Lbs_done

        /* len = hi - lo ; step = len >> 1 ; pos = lo + step */
        movq    %rax, %rdx
        subq    %r9, %rdx
        shrq    $1, %rdx
        leaq    (%r9,%rdx), %r11        /* pos  (reuses r11 for pos, key kept in... hmm) */
        /* We need the key again. Let's reload it from memory: it's cheap. */
        movq    (%r14,%r10,8), %r11     /* key */
        /* pos: */
        movq    %rax, %rdx
        subq    %r9, %rdx
        shrq    $1, %rdx
        leaq    (%r9,%rdx), %rcx        /* pos */

        cmpq    $3, %rdx
        jb      .Lcheck_scalar

        /* Vectorized probe of 4 elements at pos .. pos+3 */
        /* Compute base = sorted + pos*8 */
        leaq    (%r12,%rcx,8), %rdi
        vmovdqu (%rdi), %ymm1
        /* Broadcast key into ymm2 */
        movq    %r11, %rax
        vmovq   %rax, %xmm2
        vpbroadcastq %xmm2, %ymm2
        /* val >= key?  mask = (val > key) OR (val == key) */
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpcmpeqq %ymm2, %ymm1, %ymm4
        vpor     %ymm3, %ymm4, %ymm4
        vptest   %ymm4, %ymm4           /* sets ZF if all zero */
        movq    %r13, %rax              /* recover hi (rax was clobbered) */
        jz      .Lvector_miss

        /* min set bit (i.e., smallest lane where val >= key) */
        vpmovmskb %ymm4, %edx
        bsfl    %edx, %edx
        /* best = pos + bit */
        leaq    (%rcx,%rdx), %r8
        /* hi = pos + bit */
        leaq    (%rcx,%rdx), %rax
        jmp     .Lbs_check

.Lvector_miss:
        /* no element in [pos..pos+3] >= key ; lo = pos + 4 */
        leaq    4(%rcx), %r9
        jmp     .Lbs_check

.Lcheck_scalar:
        /* Load sorted[pos] */
        movq    (%r12,%rcx,8), %rdx
        cmpq    %r11, %rdx
        jge     .Lscalar_hit
        /* val < key : lo = pos + 1 */
        leaq    1(%rcx), %r9
        jmp     .Lbs_check

.Lscalar_hit:
        movq    %rcx, %r8               /* best = pos */
        movq    %rcx, %rax              /* hi = pos */
        jmp     .Lbs_check

.Lbs_done:
        /* Store result idx[t] = best */
        movq    %r8, (%rbx,%r10,8)

        incq    %r10
        cmpq    %r15, %r10
        jl      .Lloop_q

        popq    %r15
        .cfi_def_cfa_offset 40
        popq    %r14
        .cfi_def_cfa_offset 32
        popq    %r13
        .cfi_def_cfa_offset 24
        popq    %r12
        .cfi_def_cfa_offset 16
        popq    %rbx
        .cfi_def_cfa_offset 8

        vzeroupper
        ret
        .cfi_endproc


