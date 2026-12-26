/* syrk: C := beta*C + alpha*A*A^T  (lower triangle only, including diagonal)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * SysV AMD64:
 *   rdi = n
 *   rsi = m
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C   (n x n, row-major)
 *   rcx = A   (n x m, row-major)
 *
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  syrk
        .type   syrk,@function
syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi,%rdi
        jle     .Lret

        xorq    %r8,%r8                 /* i = 0 */

/* ------------------------------------------------------------------ */
/* row loop                                                           */
/* ------------------------------------------------------------------ */
.Lrow:
        movq    %r8,%rax
        imulq   %rsi,%rax
        leaq    (%rcx,%rax,8),%r9       /* r9  = A + i*m      (A row i)  */
        movq    %r8,%rax
        imulq   %rdi,%rax
        leaq    (%rdx,%rax,8),%r10      /* r10 = C + i*n      (C row i)  */

        xorq    %r11,%r11               /* j = 0 */

/* ------------------------------------------------------------------ */
/* j loop, two columns at a time (valid while j+1 <= i, i.e. j < i)    */
/* ------------------------------------------------------------------ */
.Ljpair:
        cmpq    %r8,%r11
        jge     .Ljsingle

        movq    %r11,%rax
        imulq   %rsi,%rax
        leaq    (%rcx,%rax,8),%rbx      /* rbx = A + j*m     (A row j)   */
        leaq    (%rbx,%rsi,8),%r15      /* r15 = A + (j+1)*m             */

        vxorpd  %ymm2,%ymm2,%ymm2       /* acc j   lo */
        vxorpd  %ymm3,%ymm3,%ymm3       /* acc j   hi */
        vxorpd  %ymm4,%ymm4,%ymm4       /* acc j+1 lo */
        vxorpd  %ymm5,%ymm5,%ymm5       /* acc j+1 hi */

        xorq    %r12,%r12               /* k = 0 */
        movq    %rsi,%r13
        andq    $-8,%r13                /* m & ~7 */
        jz      .Lp8done

.Lp8:
        vmovupd (%r9,%r12,8),%ymm6
        vmovupd 32(%r9,%r12,8),%ymm7
        vmulpd  (%rbx,%r12,8),%ymm6,%ymm8
        vmulpd  32(%rbx,%r12,8),%ymm7,%ymm9
        vmulpd  (%r15,%r12,8),%ymm6,%ymm10
        vmulpd  32(%r15,%r12,8),%ymm7,%ymm11
        vaddpd  %ymm8,%ymm2,%ymm2
        vaddpd  %ymm9,%ymm3,%ymm3
        vaddpd  %ymm10,%ymm4,%ymm4
        vaddpd  %ymm11,%ymm5,%ymm5
        addq    $8,%r12
        cmpq    %r13,%r12
        jb      .Lp8

.Lp8done:
        vaddpd  %ymm3,%ymm2,%ymm2
        vaddpd  %ymm5,%ymm4,%ymm4

        movq    %rsi,%r13
        andq    $-4,%r13                /* m & ~3 */
        cmpq    %r13,%r12
        jae     .Lp4done
        vmovupd (%r9,%r12,8),%ymm6
        vmulpd  (%rbx,%r12,8),%ymm6,%ymm8
        vmulpd  (%r15,%r12,8),%ymm6,%ymm10
        vaddpd  %ymm8,%ymm2,%ymm2
        vaddpd  %ymm10,%ymm4,%ymm4
        addq    $4,%r12

.Lp4done:
        /* horizontal reductions */
        vextractf128 $1,%ymm2,%xmm6
        vaddpd  %xmm6,%xmm2,%xmm2
        vunpckhpd %xmm2,%xmm2,%xmm6
        vaddsd  %xmm6,%xmm2,%xmm2
        vextractf128 $1,%ymm4,%xmm7
        vaddpd  %xmm7,%xmm4,%xmm4
        vunpckhpd %xmm4,%xmm4,%xmm7
        vaddsd  %xmm7,%xmm4,%xmm4

.Lp1:
        cmpq    %rsi,%r12
        jae     .Lp1done
        vmovsd  (%r9,%r12,8),%xmm6
        vmulsd  (%rbx,%r12,8),%xmm6,%xmm8
        vmulsd  (%r15,%r12,8),%xmm6,%xmm10
        vaddsd  %xmm8,%xmm2,%xmm2
        vaddsd  %xmm10,%xmm4,%xmm4
        incq    %r12
        jmp     .Lp1

.Lp1done:
        vmulsd  %xmm0,%xmm2,%xmm2       /* alpha*dot0 */
        vmulsd  %xmm0,%xmm4,%xmm4       /* alpha*dot1 */
        vmovsd  (%r10,%r11,8),%xmm6
        vmovsd  8(%r10,%r11,8),%xmm7
        vmulsd  %xmm1,%xmm6,%xmm6       /* beta*C0 */
        vmulsd  %xmm1,%xmm7,%xmm7       /* beta*C1 */
        vaddsd  %xmm6,%xmm2,%xmm2
        vaddsd  %xmm7,%xmm4,%xmm4
        vmovsd  %xmm2,(%r10,%r11,8)
        vmovsd  %xmm4,8(%r10,%r11,8)

        addq    $2,%r11
        jmp     .Ljpair

/* ------------------------------------------------------------------ */
/* leftover single column (j == i at most once)                        */
/* ------------------------------------------------------------------ */
.Ljsingle:
        cmpq    %r8,%r11
        jg      .Lrowdone

        movq    %r11,%rax
        imulq   %rsi,%rax
        leaq    (%rcx,%rax,8),%rbx      /* A + j*m */

        vxorpd  %ymm2,%ymm2,%ymm2
        vxorpd  %ymm3,%ymm3,%ymm3

        xorq    %r12,%r12
        movq    %rsi,%r13
        andq    $-8,%r13
        jz      .Ls8done

.Ls8:
        vmovupd (%r9,%r12,8),%ymm6
        vmovupd 32(%r9,%r12,8),%ymm7
        vmulpd  (%rbx,%r12,8),%ymm6,%ymm8
        vmulpd  32(%rbx,%r12,8),%ymm7,%ymm9
        vaddpd  %ymm8,%ymm2,%ymm2
        vaddpd  %ymm9,%ymm3,%ymm3
        addq    $8,%r12
        cmpq    %r13,%r12
        jb      .Ls8

.Ls8done:
        vaddpd  %ymm3,%ymm2,%ymm2

        movq    %rsi,%r13
        andq    $-4,%r13
        cmpq    %r13,%r12
        jae     .Ls4done
        vmovupd (%r9,%r12,8),%ymm6
        vmulpd  (%rbx,%r12,8),%ymm6,%ymm8
        vaddpd  %ymm8,%ymm2,%ymm2
        addq    $4,%r12

.Ls4done:
        vextractf128 $1,%ymm2,%xmm6
        vaddpd  %xmm6,%xmm2,%xmm2
        vunpckhpd %xmm2,%xmm2,%xmm6
        vaddsd  %xmm6,%xmm2,%xmm2

.Ls1:
        cmpq    %rsi,%r12
        jae     .Ls1done
        vmovsd  (%r9,%r12,8),%xmm6
        vmulsd  (%rbx,%r12,8),%xmm6,%xmm8
        vaddsd  %xmm8,%xmm2,%xmm2
        incq    %r12
        jmp     .Ls1

.Ls1done:
        vmulsd  %xmm0,%xmm2,%xmm2
        vmovsd  (%r10,%r11,8),%xmm6
        vmulsd  %xmm1,%xmm6,%xmm6
        vaddsd  %xmm6,%xmm2,%xmm2
        vmovsd  %xmm2,(%r10,%r11,8)

        incq    %r11
        jmp     .Ljsingle

.Lrowdone:
        incq    %r8
        cmpq    %rdi,%r8
        jb      .Lrow

.Lret:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   syrk,.-syrk
        .section .note.GNU-stack,"",@progbits
