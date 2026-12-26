        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        /*
         * System V arguments:
         *   rdi = ni, rsi = nj, rdx = nk, rcx = nl,
         *   xmm0 = alpha, xmm1 = beta,
         *   r8 = tmp, r9 = A,
         *   8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
         *
         * push rbx,rbp,r12,r13,r14,r15  -> 48 bytes, so B/C/D are
         * then at 56/64/72(%rsp).
         */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %r10              /* B */
        movq    64(%rsp), %r11              /* C */
        movq    72(%rsp), %r12              /* D */

        /* =========================================================
         * Phase 1:  tmp = alpha * A * B
         * =========================================================
         * r13 = row i of tmp (advances 8*nj)
         * r14 = row i of A   (advances 8*nk)
         * r15 = row k of B   (restarted from r10 for every i,
         *                     advances 8*nj inside the k loop)
         */
        movq    %r9, %r14                   /* A row i   */
        movq    %r8, %r13                   /* tmp row i */
        movq    %rsi, %r9
        andq    $-4, %r9                    /* r9 = nj & ~3 */
        xorl    %ebx, %ebx                  /* i = 0 */

.Li1:
        /* ---- zero the tmp row (its initial contents are undefined) */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax
.Lz_vec:
        cmpq    %r9, %rax
        jae     .Lz_tail
        vmovupd %ymm2, (%r13, %rax, 8)
        addq    $4, %rax
        jmp     .Lz_vec
.Lz_tail:
        cmpq    %rsi, %rax
        jae     .Lz_done
        movq    $0, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lz_tail
.Lz_done:

        /* ---- over k: tmp[i][j] += (alpha * A[i][k]) * B[k][j] */
        xorl    %ebp, %ebp                  /* k = 0 */
        movq    %r10, %r15                  /* B row k */
.Lk:
        cmpq    %rdx, %rbp
        jae     .Lk_done

        vmovsd  (%r14, %rbp, 8), %xmm2      /* A[i][k]        */
        vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * A[i][k]*/
        vbroadcastsd %xmm2, %ymm2

        xorl    %eax, %eax                  /* j = 0 */
.Lj_vec:
        cmpq    %r9, %rax
        jae     .Lj_tail
        vmovupd (%r15, %rax, 8), %ymm3      /* B[k][j..j+3]       */
        vmulpd  %ymm2, %ymm3, %ymm3         /* s * B[k][..]       */
        vaddpd  (%r13, %rax, 8), %ymm3, %ymm4
        vmovupd %ymm4, (%r13, %rax, 8)
        addq    $4, %rax
        jmp     .Lj_vec
.Lj_tail:
        cmpq    %rsi, %rax
        jae     .Lj_done
        vmovsd  (%r15, %rax, 8), %xmm3      /* B[k][j]            */
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r13, %rax, 8), %xmm3, %xmm4
        vmovsd  %xmm4, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lj_tail
.Lj_done:
        incq    %rbp
        leaq    (%r15, %rsi, 8), %r15       /* next B row: 8*nj   */
        jmp     .Lk
.Lk_done:

        incq    %rbx
        leaq    (%r13, %rsi, 8), %r13       /* next tmp row: 8*nj */
        leaq    (%r14, %rdx, 8), %r14       /* next A row: 8*nk   */
        cmpq    %rdi, %rbx
        jb      .Li1

        /* =========================================================
         * Phase 2:  D = beta * D + tmp * C
         * =========================================================
         * r13 = row i of tmp (advances 8*nj)
         * r14 = row i of D   (advances 8*nl)
         * r15 = row j of C   (restarted from r11 for every i,
         *                     advances 8*nl inside the j loop)
         */
        movq    %rcx, %r9
        andq    $-4, %r9                    /* r9 = nl & ~3 */
        vbroadcastsd %xmm1, %ymm3           /* beta broadcast */

        movq    %r8, %r13                   /* tmp row i  */
        movq    %r12, %r14                  /* D row i    */
        xorl    %ebx, %ebx                  /* i = 0 */

.Li2:
        /* ---- scale the D row by beta */
        xorl    %eax, %eax
.Ls_vec:
        cmpq    %r9, %rax
        jae     .Ls_tail
        vmovupd (%r14, %rax, 8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm5
        vmovupd %ymm5, (%r14, %rax, 8)
        addq    $4, %rax
        jmp     .Ls_vec
.Ls_tail:
        cmpq    %rcx, %rax
        jae     .Ls_done
        vmovsd  (%r14, %rax, 8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm5
        vmovsd  %xmm5, (%r14, %rax, 8)
        incq    %rax
        jmp     .Ls_tail
.Ls_done:

        /* ---- over j: D[i][l] += tmp[i][j] * C[j][l] */
        xorl    %ebp, %ebp                  /* j = 0 */
        movq    %r11, %r15                  /* C row j */
.Lc:
        cmpq    %rsi, %rbp
        jae     .Lc_done

        vmovsd  (%r13, %rbp, 8), %xmm2      /* tmp[i][j] */
        vbroadcastsd %xmm2, %ymm2

        xorl    %eax, %eax                  /* l = 0 */
.Ll_vec:
        cmpq    %r9, %rax
        jae     .Ll_tail
        vmovupd (%r15, %rax, 8), %ymm4      /* C[j][l..l+3]       */
        vmulpd  %ymm2, %ymm4, %ymm5         /* tmp[i][j] * C[j][..] */
        vaddpd  (%r14, %rax, 8), %ymm5, %ymm4
        vmovupd %ymm4, (%r14, %rax, 8)
        addq    $4, %rax
        jmp     .Ll_vec
.Ll_tail:
        cmpq    %rcx, %rax
        jae     .Ll_done
        vmovsd  (%r15, %rax, 8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm5
        vaddsd  (%r14, %rax, 8), %xmm5, %xmm4
        vmovsd  %xmm4, (%r14, %rax, 8)
        incq    %rax
        jmp     .Ll_tail
.Ll_done:
        incq    %rbp
        leaq    (%r15, %rcx, 8), %r15       /* next C row: 8*nl   */
        jmp     .Lc
.Lc_done:

        incq    %rbx
        leaq    (%r13, %rsi, 8), %r13       /* next tmp row: 8*nj */
        leaq    (%r14, %rcx, 8), %r14       /* next D row: 8*nl   */
        cmpq    %rdi, %rbx
        jb      .Li2

        /* ---- epilogue */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
