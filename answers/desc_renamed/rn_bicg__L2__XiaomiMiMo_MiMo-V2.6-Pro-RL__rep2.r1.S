/*
 *  void fwd_bwd_apply(const double *w, double *g, const double *M, long cols,
 *                     double *h, const double *z, long rows);
 *
 *      g = M   * w        (g has rows elements)
 *      h = M^T * z        (h has cols elements)
 *
 *  M is rows x cols, column major:   M(i,j) == M[j*rows + i]
 *
 *  The whole matrix is streamed exactly once; every column of M is used
 *  both to update g (axpy with w[j]) and to fill the dot product that
 *  produces h[j].
 *
 *  System V AMD64:  rdi=w  rsi=g  rdx=M  rcx=cols  r8=h  r9=z  rows=8(%rsp)
 *
 *  Registers used inside:
 *      %r12 = rows        %r13 = remaining columns
 *      %r14 = w pointer   %r15 = h pointer   %rbx = M column pointer
 *      0(%rsp) = g base   8(%rsp) = z base
 */

        .text
        .globl  fwd_bwd_apply
        .type   fwd_bwd_apply, @function
        .p2align 4
fwd_bwd_apply:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* 0(g base), 8(z base); rows @ 72(%rsp) */

        movq    %rsi, 0(%rsp)           /* g base (fixed)   */
        movq    %r9,  8(%rsp)           /* z base (fixed)   */
        movq    %rdx, %r10              /* M                */
        movq    %rcx, %r11              /* cols             */
        movq    %rdi, %r14              /* w                */
        movq    %r8,  %r15              /* h                */

        /* --- AVX availability ---------------------------------------------
           CPUID.1:ECX bit 27 (OSXSAVE) and bit 28 (AVX) must be set,
           and XGETBV(0) bits 1:2 (XMM+YMM state) must be set.             */
        movl    $1, %eax
        cpuid
        movl    %ecx, %eax
        andl    $0x18000000, %eax
        cmpl    $0x18000000, %eax
        jne     .Lno_avx
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax
        cmpl    $6, %eax
        jne     .Lno_avx

        /* ==================================================================
           AVX path : 8 rows / 4 rows / scalar
           ================================================================== */
        movq    72(%rsp), %r12          /* rows */
        movq    %r11, %r13              /* cols */
        movq    %r10, %rbx              /* M    */

        /* ---- g = 0 (its initial contents are undefined) ---- */
        movq    0(%rsp), %rsi
        movq    %r12, %rax
        vxorpd  %ymm0, %ymm0, %ymm0
        cmpq    $4, %rax
        jb      .Lavx_zero_tail
        .p2align 4
.Lavx_zero:
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lavx_zero
.Lavx_zero_tail:
        testq   %rax, %rax
        jz      .Lavx_zero_done
.Lavx_zero_1:
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        decq    %rax
        jnz     .Lavx_zero_1
.Lavx_zero_done:

        /* ---- column loop ---- */
        .p2align 4
.Lavx_col:
        vbroadcastsd (%r14), %ymm7      /* w[j] in all 4 lanes          */
        vxorpd  %ymm6, %ymm6, %ymm6     /* dot accumulator A            */
        vxorpd  %ymm9, %ymm9, %ymm9     /* dot accumulator B            */
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar dot accumulator (1..3)*/
        movq    0(%rsp), %rsi           /* g pointer                    */
        movq    8(%rsp), %r9            /* z pointer                    */
        movq    %r12, %rax              /* row counter                  */

        cmpq    $8, %rax
        jb      .Lavx_col4
        .p2align 4
.Lavx_col8:
        vmovupd    (%rbx), %ymm0        /* M column rows k*8 .. +3      */
        vmovupd  32(%rbx), %ymm1        /* M column rows k*8+4 .. +7    */
        vmovupd    (%r9),  %ymm2        /* z                            */
        vmovupd  32(%r9),  %ymm3
        vmulpd     %ymm2, %ymm0, %ymm4  /* M*z  -> dot                  */
        vmulpd     %ymm3, %ymm1, %ymm8
        vaddpd     %ymm4, %ymm6, %ymm6
        vaddpd     %ymm8, %ymm9, %ymm9
        vmovupd    (%rsi), %ymm10       /* g                            */
        vmovupd  32(%rsi), %ymm11
        vmulpd     %ymm7, %ymm0, %ymm12 /* M*w                          */
        vmulpd     %ymm7, %ymm1, %ymm13
        vaddpd     %ymm12, %ymm10, %ymm10
        vaddpd     %ymm13, %ymm11, %ymm11
        vmovupd    %ymm10,   (%rsi)     /* g += M*w                     */
        vmovupd    %ymm11, 32(%rsi)
        addq    $64, %rbx
        addq    $64, %r9
        addq    $64, %rsi
        subq    $8, %rax
        cmpq    $8, %rax
        jae     .Lavx_col8

.Lavx_col4:
        cmpq    $4, %rax
        jb      .Lavx_col_tail
        vmovupd    (%rbx), %ymm0
        vmovupd    (%r9),  %ymm1
        vmovupd    (%rsi), %ymm2
        vmulpd     %ymm1, %ymm0, %ymm3
        vaddpd     %ymm3, %ymm6, %ymm6
        vmulpd     %ymm7, %ymm0, %ymm4
        vaddpd     %ymm4, %ymm2, %ymm2
        vmovupd    %ymm2, (%rsi)
        addq    $32, %rbx
        addq    $32, %r9
        addq    $32, %rsi
        subq    $4, %rax                /* now 0 <= rax < 4             */

.Lavx_col_tail:
        testq   %rax, %rax
        jz      .Lavx_col_reduce
.Lavx_col_tail_loop:
        vmovsd  (%rbx), %xmm0
        vmovsd  (%r9),  %xmm1
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm1, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5     /* tail part of the dot product */
        vmulsd  %xmm7, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rbx
        addq    $8, %r9
        addq    $8, %rsi
        decq    %rax
        jnz     .Lavx_col_tail_loop

        /* ---- h[j] = sum of all partial sums ---- */
.Lavx_col_reduce:
        vaddpd  %ymm9, %ymm6, %ymm6
        vextractf128 $1, %ymm6, %xmm0
        vaddpd  %xmm0, %xmm6, %xmm0     /* 2 partial sums               */
        vaddsd  %xmm5, %xmm0, %xmm0     /* + scalar tail part           */
        vshufpd $1, %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)

        addq    $8, %r14                /* next w[j]                    */
        addq    $8, %r15                /* next h[j]                    */
        decq    %r13
        jnz     .Lavx_col

        vzeroupper
        jmp     .Ldone

        /* ==================================================================
           SSE2 path : 2 rows / scalar (used when AVX is not available)
           ================================================================== */
        .p2align 4
.Lno_avx:
        movq    72(%rsp), %r12
        movq    %r11, %r13
        movq    %r10, %rbx

        /* ---- g = 0 ---- */
        movq    0(%rsp), %rsi
        movq    %r12, %rax
        pxor    %xmm0, %xmm0
        cmpq    $2, %rax
        jb      .Ls_zero_tail
        .p2align 4
.Ls_zero:
        movupd  %xmm0, (%rsi)
        addq    $16, %rsi
        subq    $2, %rax
        cmpq    $2, %rax
        jae     .Ls_zero
.Ls_zero_tail:
        testq   %rax, %rax
        jz      .Ls_zero_done
        movsd   %xmm0, (%rsi)
.Ls_zero_done:

        /* ---- column loop ---- */
        .p2align 4
.Ls_col:
        movsd   (%r14), %xmm7
        unpcklpd %xmm7, %xmm7           /* w[j] in both lanes           */
        pxor    %xmm6, %xmm6            /* dot accumulator (2 lanes)    */
        pxor    %xmm5, %xmm5            /* tail scalar accumulator      */
        movq    0(%rsp), %rsi
        movq    8(%rsp), %r9
        movq    %r12, %rax

        cmpq    $2, %rax
        jb      .Ls_tail
        .p2align 4
.Ls_vec:
        movupd  (%rbx), %xmm0           /* M column pair                */
        movupd  (%r9),  %xmm1           /* z pair                       */
        movupd  (%rsi), %xmm2           /* g pair                       */
        movapd  %xmm0, %xmm3
        mulpd   %xmm1, %xmm3            /* M*z                          */
        addpd   %xmm3, %xmm6
        movapd  %xmm0, %xmm4
        mulpd   %xmm7, %xmm4            /* M*w                          */
        addpd   %xmm4, %xmm2
        movupd  %xmm2, (%rsi)           /* g += M*w                     */
        addq    $16, %rbx
        addq    $16, %r9
        addq    $16, %rsi
        subq    $2, %rax
        cmpq    $2, %rax
        jae     .Ls_vec

.Ls_tail:
        testq   %rax, %rax
        jz      .Ls_reduced
        movsd   (%rbx), %xmm0
        movsd   (%r9),  %xmm1
        movsd   (%rsi), %xmm2
        movapd  %xmm0, %xmm3
        mulsd   %xmm1, %xmm3
        addsd   %xmm3, %xmm5
        mulsd   %xmm7, %xmm0
        addsd   %xmm0, %xmm2
        movsd   %xmm2, (%rsi)
.Ls_reduced:
        movapd  %xmm6, %xmm0
        movhlps %xmm6, %xmm0            /* xmm0.low = upper partial     */
        addsd   %xmm6, %xmm0            /* + lower partial              */
        addsd   %xmm5, %xmm0            /* + scalar tail                */
        movsd   %xmm0, (%r15)

        addq    $8, %r14
        addq    $8, %r15
        decq    %r13
        jnz     .Ls_col

        /* ================================================================== */
.Ldone:
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   fwd_bwd_apply, .-fwd_bwd_apply

        .section .note.GNU-stack,"",@progbits
