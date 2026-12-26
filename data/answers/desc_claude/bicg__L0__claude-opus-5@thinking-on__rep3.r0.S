/* bicg: s = A^T * r (accumulated), q = A * p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 16(%rbp) = r
 *
 * A is n x m, row-major.
 */

        .text
        .globl  bicg
        .type   bicg,@function
bicg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    16(%rbp), %r10          /* r pointer (7th argument) */

        /* ---------------- s[0..m-1] = 0.0 ---------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %r11, %r11
        movq    %rdi, %r14
        andq    $-4, %r14               /* m & ~3 */
.Lzero4:
        cmpq    %r14, %r11
        jge     .Lzero4done
        vmovupd %ymm0, (%rcx,%r11,8)
        addq    $4, %r11
        jmp     .Lzero4
.Lzero4done:
        cmpq    %rdi, %r11
        jge     .Lzerodone
.Lzero1:
        vmovsd  %xmm0, (%rcx,%r11,8)
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lzero1
.Lzerodone:

        /* ---------------- outer loop over rows i ---------------- */
        xorq    %r12, %r12              /* i = 0 */
        movq    %rdi, %r13              /* m */

.Louter:
        cmpq    %rsi, %r12
        jge     .Ldone

        vbroadcastsd (%r10,%r12,8), %ymm1       /* ymm1 = r[i] (all lanes) */
        vxorpd  %ymm2, %ymm2, %ymm2             /* q accumulator 0 */
        vxorpd  %ymm6, %ymm6, %ymm6             /* q accumulator 1 */
        xorq    %r11, %r11                      /* j = 0 */

        /* -------- 8 doubles per iteration -------- */
        movq    %r13, %r14
        andq    $-8, %r14
.Lin8:
        cmpq    %r14, %r11
        jge     .Lin8done
        vmovupd (%rdx,%r11,8), %ymm3
        vmovupd 32(%rdx,%r11,8), %ymm7
        vmulpd  %ymm1, %ymm3, %ymm4
        vmulpd  %ymm1, %ymm7, %ymm8
        vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
        vaddpd  32(%rcx,%r11,8), %ymm8, %ymm8
        vmovupd %ymm4, (%rcx,%r11,8)
        vmovupd %ymm8, 32(%rcx,%r11,8)
        vmulpd  (%r9,%r11,8), %ymm3, %ymm5
        vmulpd  32(%r9,%r11,8), %ymm7, %ymm9
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm6, %ymm6
        addq    $8, %r11
        jmp     .Lin8
.Lin8done:
        vaddpd  %ymm6, %ymm2, %ymm2

        /* -------- 4 doubles per iteration -------- */
        movq    %r13, %r14
        andq    $-4, %r14
.Lin4:
        cmpq    %r14, %r11
        jge     .Lin4done
        vmovupd (%rdx,%r11,8), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm4
        vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%r11,8)
        vmulpd  (%r9,%r11,8), %ymm3, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        addq    $4, %r11
        jmp     .Lin4
.Lin4done:

        /* -------- horizontal reduction of q accumulator -------- */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        /* -------- scalar tail -------- */
.Lin1:
        cmpq    %r13, %r11
        jge     .Lin1done
        vmovsd  (%rdx,%r11,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm4
        vaddsd  (%rcx,%r11,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%r11,8)
        vmulsd  (%r9,%r11,8), %xmm3, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        incq    %r11
        jmp     .Lin1
.Lin1done:

        vmovsd  %xmm2, (%r8,%r12,8)     /* q[i] */

        leaq    (%rdx,%r13,8), %rdx     /* A += m  (next row) */
        incq    %r12
        jmp     .Louter

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
