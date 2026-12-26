/* bicg: s = A^T * r ; q = A * p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   rdi = m
 *   rsi = n
 *   rdx = A        (n x m, row-major)
 *   rcx = s        (m elements, output)
 *   r8  = q        (n elements, output)
 *   r9  = p        (m elements)
 *   [rsp+8] = r    (n elements)
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    32(%rsp), %r10          /* r pointer (8 + 3*8 = 32)         */

        movq    %rdi, %r12
        andq    $-4, %r12               /* m rounded down to multiple of 4  */
        movq    %rdi, %r13
        andq    $-8, %r13               /* m rounded down to multiple of 8  */
        movq    %rdi, %r14
        shlq    $3, %r14                /* row stride in bytes = m*8        */

/* ---------------- s[0..m-1] = 0.0 ---------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        .p2align 4
.Lzero4:
        cmpq    %r12, %rax
        jge     .Lzero1
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzero4
        .p2align 4
.Lzero1:
        cmpq    %rdi, %rax
        jge     .Louter_init
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzero1

/* ---------------- main loop over rows ---------------- */
.Louter_init:
        xorq    %r11, %r11              /* i = 0 */
        .p2align 4
.Louter:
        cmpq    %rsi, %r11
        jge     .Ldone

        vbroadcastsd (%r10,%r11,8), %ymm15      /* r[i] in all lanes */
        vxorpd  %ymm14, %ymm14, %ymm14          /* q accumulator 0   */
        vxorpd  %ymm13, %ymm13, %ymm13          /* q accumulator 1   */
        xorq    %rax, %rax                      /* j = 0             */

        /* ---- 8 doubles per iteration ---- */
        .p2align 4
.Lj8:
        cmpq    %r13, %rax
        jge     .Lj8_end

        vmovupd (%rdx,%rax,8), %ymm0
        vmovupd 32(%rdx,%rax,8), %ymm1

        vmulpd  %ymm15, %ymm0, %ymm2
        vmulpd  %ymm15, %ymm1, %ymm3
        vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
        vaddpd  32(%rcx,%rax,8), %ymm3, %ymm3
        vmovupd %ymm2, (%rcx,%rax,8)
        vmovupd %ymm3, 32(%rcx,%rax,8)

        vmulpd  (%r9,%rax,8), %ymm0, %ymm4
        vmulpd  32(%r9,%rax,8), %ymm1, %ymm5
        vaddpd  %ymm4, %ymm14, %ymm14
        vaddpd  %ymm5, %ymm13, %ymm13

        addq    $8, %rax
        jmp     .Lj8
        .p2align 4
.Lj8_end:
        vaddpd  %ymm13, %ymm14, %ymm14

        /* ---- 4 doubles per iteration ---- */
        .p2align 4
.Lj4:
        cmpq    %r12, %rax
        jge     .Lj4_end

        vmovupd (%rdx,%rax,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm2
        vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%rax,8)
        vmulpd  (%r9,%rax,8), %ymm0, %ymm4
        vaddpd  %ymm4, %ymm14, %ymm14

        addq    $4, %rax
        jmp     .Lj4
        .p2align 4
.Lj4_end:

        /* horizontal sum of ymm14 -> xmm0 */
        vextractf128 $1, %ymm14, %xmm0
        vaddpd  %xmm0, %xmm14, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* ---- scalar remainder ---- */
        .p2align 4
.Lj1:
        cmpq    %rdi, %rax
        jge     .Lj1_end

        vmovsd  (%rdx,%rax,8), %xmm2
        vmulsd  %xmm15, %xmm2, %xmm3
        vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)
        vmulsd  (%r9,%rax,8), %xmm2, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        incq    %rax
        jmp     .Lj1
        .p2align 4
.Lj1_end:
        vmovsd  %xmm0, (%r8,%r11,8)

        addq    %r14, %rdx              /* next row */
        incq    %r11
        jmp     .Louter

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
