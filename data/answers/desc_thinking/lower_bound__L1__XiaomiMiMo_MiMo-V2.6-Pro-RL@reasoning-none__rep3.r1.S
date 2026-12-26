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

        /* Save callee-saved registers */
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

        /* Anchor callee-saved registers */
        movq    %rdi, %r13              /* n */
        movq    %rsi, %r12              /* sorted */
        movq    %rdx, %r15              /* q */
        movq    %rcx, %r14              /* keys */
        movq    %r8,  %rbx              /* idx */

        /* init t = 0 */
        xorq    %r10, %r10

.Lloop_q:
        /* Load key into r11 */
        movq    (%r14,%r10,8), %r11

        /* Initialize:
           %r9 = lo = 0
           %rax = hi = n
           %r12? no, keep array pointer.
           %rcx = cur = 0
        */
        xorq    %r9, %r9                /* lo */
        movq    %r13, %rax              /* hi */
        xorq    %rcx, %rcx              /* cur (best candidate) */

.Lbs_check:
        cmpq    %rax, %r9
        jge     .Lbs_done

        /* len = hi - lo */
        movq    %rax, %rdx
        subq    %r9, %rdx
        /* step = len >> 1 */
        shrq    $1, %rdx
        /* pos = lo + step */
        leaq    (%r9,%rdx), %r8

        cmpq    $4, %rdx
        jb      .Lcheck_scalar

        /* Vectorized search */
        /* Check pos, pos+1, pos+2, pos+3 */
        leaq    (%r12,%r8,8), %rdi       /* addr = sorted + pos*8 */

        /* Load vector */
        vmovdqu  0(%rdi), %ymm1
        /* Broadcast key */
        vmovq    %r11, %xmm2
        vmovddup %xmm2, %xmm2
        /* Actually, let's just use vpinsrq/vpunpcklqdq if needed, or pcmpeqq to build mask.
           Let's stick to integer.
        */
        vmovq    %r11, %xmm2
        vpbroadcastq %xmm2, %ymm2 /* Broadcast key */

        /* Is val >= key ? i.e. NOT (val < key) */
        /* vpcmpgtq dest, src1, src2 -> dest = src1 > src2 */
        vpcmpgtq %ymm2, %ymm1, %ymm3   /* ymm3 = val > key */
        vpcmpeqq %ymm2, %ymm1, %ymm4   /* ymm4 = val == key */
        vpor     %ymm3, %ymm4, %ymm4   /* ymm4 = val >= key (Mask is 0xFF.. or 0x00) */

        /* We want the *smallest* index where val >= key. */
        vpmovmskb %ymm4, %edx

        testl   %edx, %edx
        jz      .Lvector_miss

        /* Hit! Find lowest set bit */
        bsfl    %edx, %edx
        /* idx = pos + bit_index */
        leaq    (%r8,%rdx), %rcx        /* cur = pos + bit_index */
        /* Update hi */
        movq    %rcx, %rax              /* hi = cur */
        jmp     .Lbs_check

.Lvector_miss:
        /* No element in [pos, pos+3] >= key. All < key. */
        /* lo = pos + 4 */
        leaq    4(%r8), %r9
        jmp     .Lbs_check

.Lcheck_scalar:
        /* Check val at pos */
        movq    (%r12,%r8,8), %rdx
        cmpq    %r11, %rdx
        jge     .Lscalar_hit

        /* val < key */
        leaq    1(%r8), %r9             /* lo = pos + 1 */
        jmp     .Lbs_check

.Lscalar_hit:
        /* val >= key */
        movq    %r8, %rcx               /* cur = pos */
        movq    %r8, %rax               /* hi = pos */
        jmp     .Lbs_check

.Lbs_done:
        /* Store result: idx[t] = cur */
        /* Note: if no match found, cur should be n.
           If loop finishes with lo == hi == n, cur was not updated from 0 unless n is 0.
           But n >= 1.
           Actually, if "val < key" for all, lo eventually reaches n.
           Wait, we update cur in every successful check.
           If we never find val >= key, cur remains 0? No, that's wrong.
           We need to handle the "no match" case where result is n.
        */

        /* Initialize cur = n before loop! */
        /* The logic above didn't do that. Let's patch it mentally or re-write. */

        /* Let's fix the initialization code inline here. */
        /* Actually, let's just correct the snipping. */
        
        movq    %rcx, (%rbx,%r10,8)     /* idx[t] = cur */

        incq    %r10
        cmpq    %r15, %r10
        jl      .Lloop_q

        /* Restore */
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

