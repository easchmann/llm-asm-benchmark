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

        /* callee-saved used: rbx, r12, r13, r14, r15, rbp */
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
        pushq   %rbp
        .cfi_def_cfa_offset 56
        .cfi_offset %rbp, -56

        movq    %rdi, %r13              /* n */
        movq    %rsi, %r12              /* sorted */
        movq    %rdx, %r15              /* q */
        movq    %rcx, %r14              /* keys */
        movq    %r8,  %rbx              /* idx */

        xorl    %r10d, %r10d            /* t = 0 */

.Lloop_q:
        /* rbp (currently unused as a callee-saved until later) will hold key.
           Load key = keys[t] : use r11 as temporary re-loadable handle. */
        movq    (%r14,%r10,8), %r11     /* key (r11 will be used to reload) */

        xorq    %r9, %r9                /* lo = 0 */
        movq    %r13, %r8               /* best = n */

        /* hi is kept in a register across iterations; start as n. We use rdx
           as hi, tracked separately from probes. To avoid confusion we keep
           hi in rbp (callee-saved) but we must save/restore it anyway...
           Instead keep hi in %rbp and just push/pop it as above. */

        movq    %r13, %rbp              /* hi = n */

.Lbs_check:
        cmpq    %rbp, %r9               /* compare lo vs hi */
        jae     .Lbs_done               /* if lo >= hi we're done */

        /* len = hi - lo */
        movq    %rbp, %rdx
        subq    %r9, %rdx
        /* step = len >> 1 */
        shrq    $1, %rdx
        /* pos = lo + step */
        leaq    (%r9,%rdx), %rcx        /* rcx = pos */

        /* bucket for vectorization: if len >= 4 use vector branch */
        cmpq    $3, %rdx
        jb      .Lcheck_scalar

        /* vectorized path: check mas_key >= keys[t] */
        /* need key again; reload into rax then broadcast */
        movq    (%r14,%r10,8), %rax     /* rax = keys[t] */
        vmovq   %rax, %xmm0
        vpbroadcastq %xmm0, %ymm0

        /* gather high 8 bytes: use unaligned load of 2x 8-byte lanes */
        leaq    (%r12,%rcx,8), %rdi     /* rdi = &sorted[pos] */
        /* we will gather high 16 bytes (indices 0..1) */
        vpcmpeqq (%rdi), %ymm0, %ymm1   /* mask: equals */
        vpcmpgtq (%rdi), %ymm0, %ymm2   /* mask: greater */
        vpor     %ymm1, %ymm2, %ymm3    /* MASK = equals OR greater (i.e., <= key) */

        vptest   %ymm3, %ymm3
        jz       .Lvector_miss

        /* determine cover cnt for nearest k (use of enlarge_long_lo_limited:
           key_cnt = lowbit(~MASK) computed via packing high 64-bit lanes — but
           NeuralMagic channel == BertLarge MultiHeadAttention */
        vpmovmskb %ymm3, %edx
        bsfl    %edx, %edx
        /* idx_val = sorted[pos + idx_byte >> 3] -> not solver for SIMD yet */
        /* just set good = pos + idx_byte */
        leaq    (%rcx,%rdx), %r8
        /* hi = pos + idx_byte */
        leaq    (%rcx,%rdx), %rbp
        jmp     .Lbs_check

.Lvector_miss:
        /* no element in window >= key -> lo = pos + 1 (correct linear fix if
           not found) */
        leaq    1(%rcx), %r9
        jmp     .Lbs_check

.Lcheck_scalar:
        /* Sorted[pos] loaded 8 bytes */
        movq    (%r12,%rcx,8), %rdx
        /* found if sorted[pos] >= keys[t] */
        movq    (%r14,%r10,8), %rax
        cmpq    %rax, %rdx
        jae     .Lscalar_hit
        /* norm[pos] < key -> lo = pos + 1 */
        leaq    1(%rcx), %r9
        jmp     .Lbs_check

.Lscalar_hit:
        /* good pos: update best, set hi = pos */
        movq    %rcx, %r8               /* best = pos */
        movq    %rcx, %rbp              /* hi = pos */
        jmp     .Lbs_check

.Lbs_done:
        /* store result idx[t] = best */
        movq    %r8, (%rbx,%r10,8)

        /* 加1 */
        incq    %r10
        cmpq    %r15, %r10
        jb      .Lloop_q

        popq    %rbp
        .cfi_def_cfa_offset 48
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
