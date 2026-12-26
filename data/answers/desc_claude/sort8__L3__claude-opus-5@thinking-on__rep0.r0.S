/* sort8: sort each consecutive group of 8 longs ascending, in place.
 * void sort8(long n, long *a);   rdi = n, rsi = a
 * x86-64 System V, SSE2/AVX/AVX2 only.
 */

        .text

/* ---- vector compare-exchange: \a = min(a,b), \b = max(a,b) ---------------
 * \m, \t are scratch ymm registers.
 */
        .macro  VMM a, b, m, t
        vpcmpgtq  \b, \a, \m            /* m = (a > b) ? -1 : 0            */
        vblendvpd \m, \b, \a, \t        /* t = m ? b : a   = min           */
        vblendvpd \m, \a, \b, \b        /* b = m ? a : b   = max           */
        vmovapd   \t, \a
        .endm

/* ---- in-place 4x4 transpose of four ymm registers of 64-bit lanes -------
 * uses ymm8..ymm11 as scratch
 */
        .macro  TRANSP4 a, b, c, d
        vunpcklpd  \b, \a, %ymm8        /* [a0 b0 a2 b2] */
        vunpckhpd  \b, \a, %ymm9        /* [a1 b1 a3 b3] */
        vunpcklpd  \d, \c, %ymm10       /* [c0 d0 c2 d2] */
        vunpckhpd  \d, \c, %ymm11       /* [c1 d1 c3 d3] */
        vperm2f128 $0x20, %ymm10, %ymm8,  \a
        vperm2f128 $0x20, %ymm11, %ymm9,  \b
        vperm2f128 $0x31, %ymm10, %ymm8,  \c
        vperm2f128 $0x31, %ymm11, %ymm9,  \d
        .endm

/* ---- scalar compare-exchange: \a = min, \b = max, %r12 scratch --------- */
        .macro  SMM a, b
        mov     \a, %r12
        cmp     \b, \a
        cmovg   \b, \a
        cmovg   %r12, \b
        .endm

        .globl  sort8
        .type   sort8, @function
        .align  16
sort8:
        push    %rbx
        push    %r12

        shr     $3, %rdi                /* rdi = number of 8-element groups */
        jz      .Ldone

        cmp     $4, %rdi
        jb      .Ltail

/* ======================= 4 groups per iteration ======================== */
        .align  16
.Lloop4:
        vmovupd     (%rsi), %ymm0       /* group0 low  */
        vmovupd   32(%rsi), %ymm4       /* group0 high */
        vmovupd   64(%rsi), %ymm1
        vmovupd   96(%rsi), %ymm5
        vmovupd  128(%rsi), %ymm2
        vmovupd  160(%rsi), %ymm6
        vmovupd  192(%rsi), %ymm3
        vmovupd  224(%rsi), %ymm7

        TRANSP4 %ymm0, %ymm1, %ymm2, %ymm3      /* -> v0 v1 v2 v3 */
        TRANSP4 %ymm4, %ymm5, %ymm6, %ymm7      /* -> v4 v5 v6 v7 */

        /* Batcher odd-even mergesort, 19 comparators, depth 6 */
        VMM %ymm0, %ymm1, %ymm8,  %ymm9
        VMM %ymm2, %ymm3, %ymm10, %ymm11
        VMM %ymm4, %ymm5, %ymm12, %ymm13
        VMM %ymm6, %ymm7, %ymm14, %ymm15

        VMM %ymm0, %ymm2, %ymm8,  %ymm9
        VMM %ymm1, %ymm3, %ymm10, %ymm11
        VMM %ymm4, %ymm6, %ymm12, %ymm13
        VMM %ymm5, %ymm7, %ymm14, %ymm15

        VMM %ymm1, %ymm2, %ymm8,  %ymm9
        VMM %ymm5, %ymm6, %ymm10, %ymm11

        VMM %ymm0, %ymm4, %ymm8,  %ymm9
        VMM %ymm1, %ymm5, %ymm10, %ymm11
        VMM %ymm2, %ymm6, %ymm12, %ymm13
        VMM %ymm3, %ymm7, %ymm14, %ymm15

        VMM %ymm2, %ymm4, %ymm8,  %ymm9
        VMM %ymm3, %ymm5, %ymm10, %ymm11

        VMM %ymm1, %ymm2, %ymm8,  %ymm9
        VMM %ymm3, %ymm4, %ymm10, %ymm11
        VMM %ymm5, %ymm6, %ymm12, %ymm13

        TRANSP4 %ymm0, %ymm1, %ymm2, %ymm3      /* back to row order */
        TRANSP4 %ymm4, %ymm5, %ymm6, %ymm7

        vmovupd %ymm0,    (%rsi)
        vmovupd %ymm4,  32(%rsi)
        vmovupd %ymm1,  64(%rsi)
        vmovupd %ymm5,  96(%rsi)
        vmovupd %ymm2, 128(%rsi)
        vmovupd %ymm6, 160(%rsi)
        vmovupd %ymm3, 192(%rsi)
        vmovupd %ymm7, 224(%rsi)

        add     $256, %rsi
        sub     $4, %rdi
        cmp     $4, %rdi
        jae     .Lloop4

/* ====================== remaining 0..3 groups ========================== */
.Ltail:
        test    %rdi, %rdi
        jz      .Ldone

        .align  16
.Ltailloop:
        mov       (%rsi), %rax
        mov      8(%rsi), %rcx
        mov     16(%rsi), %rdx
        mov     24(%rsi), %r8
        mov     32(%rsi), %r9
        mov     40(%rsi), %r10
        mov     48(%rsi), %r11
        mov     56(%rsi), %rbx

        SMM %rax, %rcx
        SMM %rdx, %r8
        SMM %r9,  %r10
        SMM %r11, %rbx

        SMM %rax, %rdx
        SMM %rcx, %r8
        SMM %r9,  %r11
        SMM %r10, %rbx

        SMM %rcx, %rdx
        SMM %r10, %r11

        SMM %rax, %r9
        SMM %rcx, %r10
        SMM %rdx, %r11
        SMM %r8,  %rbx

        SMM %rdx, %r9
        SMM %r8,  %r10

        SMM %rcx, %rdx
        SMM %r8,  %r9
        SMM %r10, %r11

        mov     %rax,   (%rsi)
        mov     %rcx,  8(%rsi)
        mov     %rdx, 16(%rsi)
        mov     %r8,  24(%rsi)
        mov     %r9,  32(%rsi)
        mov     %r10, 40(%rsi)
        mov     %r11, 48(%rsi)
        mov     %rbx, 56(%rsi)

        add     $64, %rsi
        dec     %rdi
        jnz     .Ltailloop

.Ldone:
        vzeroupper
        pop     %r12
        pop     %rbx
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
