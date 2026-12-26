/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is n x m, row-major:  A(i,j) = A[i*m + j].
 *   q[i] = A(i,:) . p        (i = 0 .. n-1)
 *   s[j] = sum_i A(i,j)*r[i] (j = 0 .. m-1)
 *
 * Single pass over A, row by row.  Row 0 is done in "write" mode (s is
 * undefined on entry), later rows in "accumulate" mode.
 *
 * Registers:
 *   rdi = base of current A row      rsi = p        rdx = s
 *   rcx = &q[i]                      r9  = &r[i]
 *   r10 = rows left                  r11 = 8*m (row stride / tail bound)
 *   r8  = floor(m/8) (reloaded per row)
 *   rax = byte offset 8*j inside the current row
 *   ymm6 = r[i] broadcast ; ymm4/ymm5 = q dot accumulators ; xmm7 = scalar tail acc
 *   ymm0/ymm1 = A chunks ; ymm2/ymm3 = p chunks ; ymm10..12 = temporaries
 *
 * Only caller-saved registers are used, %rsp is untouched, nothing is called.
 */

        .macro  ROWBODY ACC

        /* ---- per-row setup ---- */
        vbroadcastsd    (%r9), %ymm6            /* ymm6 = r[i] */
        vxorpd          %ymm4, %ymm4, %ymm4
        vxorpd          %ymm5, %ymm5, %ymm5
        vxorpd          %xmm7, %xmm7, %xmm7
        xorl            %eax, %eax              /* j byte offset = 0 */
        movq            %r11, %r8
        shrq            $6, %r8                 /* r8 = floor(m/8) */

        testq           %r8, %r8
        jz              2f
        .p2align 4
1:
        /* ---- phase A, chunk 0: elements j..j+3 ---- */
        vmovupd         (%rdi,%rax), %ymm0      /* A row */
        vmovupd         (%rsi,%rax), %ymm2      /* p     */
        vmulpd          %ymm2, %ymm0, %ymm10
        vaddpd          %ymm10, %ymm4, %ymm4
        vmulpd          %ymm6, %ymm0, %ymm11    /* A * r[i] */
        .if \ACC
        vmovupd         (%rdx,%rax), %ymm12     /* s */
        vaddpd          %ymm12, %ymm11, %ymm11
        .endif
        vmovupd         %ymm11, (%rdx,%rax)

        /* ---- phase A, chunk 1: elements j+4..j+7 ---- */
        vmovupd         32(%rdi,%rax), %ymm1
        vmovupd         32(%rsi,%rax), %ymm3
        vmulpd          %ymm3, %ymm1, %ymm10
        vaddpd          %ymm10, %ymm5, %ymm5
        vmulpd          %ymm6, %ymm1, %ymm11
        .if \ACC
        vmovupd         32(%rdx,%rax), %ymm12
        vaddpd          %ymm12, %ymm11, %ymm11
        .endif
        vmovupd         %ymm11, 32(%rdx,%rax)

        addq            $64, %rax
        decq            %r8
        jnz             1b
2:
        /* ---- phase B: one 4-double block iff (m & 4) != 0 ---- */
        testq           $32, %r11
        jz              3f
        vmovupd         (%rdi,%rax), %ymm0
        vmovupd         (%rsi,%rax), %ymm2
        vmulpd          %ymm2, %ymm0, %ymm10
        vaddpd          %ymm10, %ymm4, %ymm4
        vmulpd          %ymm6, %ymm0, %ymm11
        .if \ACC
        vmovupd         (%rdx,%rax), %ymm12
        vaddpd          %ymm12, %ymm11, %ymm11
        .endif
        vmovupd         %ymm11, (%rdx,%rax)
        addq            $32, %rax
3:
        /* ---- phase C: scalar tail, m & 3 elements ---- */
        cmpq            %r11, %rax
        jae             4f
        vmovsd          (%rdi,%rax), %xmm0      /* A(i,j) */
        vmovsd          (%rsi,%rax), %xmm2      /* p[j]   */
        vmulsd          %xmm2, %xmm0, %xmm10
        vaddsd          %xmm10, %xmm7, %xmm7
        vmulsd          %xmm6, %xmm0, %xmm11    /* A(i,j)*r[i] */
        .if \ACC
        vmovsd          (%rdx,%rax), %xmm12     /* s[j] */
        vaddsd          %xmm12, %xmm11, %xmm11
        .endif
        vmovsd          %xmm11, (%rdx,%rax)
        addq            $8, %rax
        jmp             3b
4:
        /* ---- horizontal reduction -> q[i] ---- */
        vaddpd          %ymm5, %ymm4, %ymm4
        vextractf128    $1, %ymm4, %xmm1
        vaddpd          %xmm4, %xmm1, %xmm1     /* 2 partial sums */
        vpermilpd       $1, %xmm1, %xmm2
        vaddsd          %xmm2, %xmm1, %xmm1
        vaddsd          %xmm7, %xmm1, %xmm1     /* + scalar tail */
        vmovsd          %xmm1, (%rcx)
        addq            $8, %rcx                /* next q[i] */
        .endm

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        /* ---- argument shuffling (order is clobber-free) ---- */
        movq            %rdi, %r11
        shlq            $3, %r11                /* r11 = 8*m */
        movq            %rsi, %r10              /* r10 = n   */
        movq            %rdx, %rdi              /* rdi = A   */
        movq            %rcx, %rdx              /* rdx = s   */
        movq            %r8, %rcx               /* rcx = q   */
        movq            %r11, %r8
        shrq            $6, %r8                 /* r8  = floor(m/8) */
        movq            %r9, %rsi               /* rsi = p   */
        movq            8(%rsp), %r9            /* r9  = r   */

        /* ---- first row: WRITE mode, s is undefined on entry ---- */
        ROWBODY 0

        addq            %r11, %rdi              /* next A row */
        addq            $8, %r9                 /* next r[i]  */
        decq            %r10
        jz              .Ldone

        .p2align 4
.Lacc:
        /* ---- remaining rows: ACCUMULATE mode ---- */
        ROWBODY 1

        addq            %r11, %rdi
        addq            $8, %r9
        decq            %r10
        jnz             .Lacc

.Ldone:
        vzeroupper
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
