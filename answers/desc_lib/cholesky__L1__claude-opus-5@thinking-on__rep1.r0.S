/* call-id: 203712 */
/* long cholesky(long n, double *A)
 *   rdi = n, rsi = A  -> rax = 0 on success, j+1 on failure
 *
 * Left-looking (dot-product) Cholesky, lower triangle, in place.
 */

        .text

/* ---------------------------------------------------------------
 * DOT1: xmm0 = sum_{k<rcx} A[k]*B[k]
 *   in:  rax = A, rbx = B, rcx = count
 *   clobbers: rdx, r11, ymm0..ymm6
 * --------------------------------------------------------------- */
.macro DOT1
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        xor     %edx, %edx
        mov     %rcx, %r11
        and     $-8, %r11
        jz      .L1a\@
.L1b\@:
        vmovupd (%rbx,%rdx,8), %ymm3
        vmovupd 32(%rbx,%rdx,8), %ymm4
        vmovupd (%rax,%rdx,8), %ymm5
        vmovupd 32(%rax,%rdx,8), %ymm6
        vmulpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        add     $8, %rdx
        cmp     %r11, %rdx
        jb      .L1b\@
.L1a\@:
        vaddpd  %ymm2, %ymm1, %ymm1
        mov     %rcx, %r11
        and     $-4, %r11
        cmp     %r11, %rdx
        jae     .L1c\@
        vmovupd (%rbx,%rdx,8), %ymm3
        vmovupd (%rax,%rdx,8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        add     $4, %rdx
.L1c\@:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0
        cmp     %rcx, %rdx
        jae     .L1e\@
.L1d\@:
        vmovsd  (%rbx,%rdx,8), %xmm3
        vmovsd  (%rax,%rdx,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        inc     %rdx
        cmp     %rcx, %rdx
        jb      .L1d\@
.L1e\@:
.endm

/* ---------------------------------------------------------------
 * DOT2: xmm0 = sum A0[k]*B[k], xmm7 = sum A1[k]*B[k]  (k < rcx)
 *   in:  rax = A0, r14 = A1, rbx = B, rcx = count
 *   clobbers: rdx, r11, ymm0..ymm9
 * --------------------------------------------------------------- */
.macro DOT2
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm8, %xmm8, %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9
        xor     %edx, %edx
        mov     %rcx, %r11
        and     $-8, %r11
        jz      .L2a\@
.L2b\@:
        vmovupd (%rbx,%rdx,8), %ymm3
        vmovupd 32(%rbx,%rdx,8), %ymm4
        vmovupd (%rax,%rdx,8), %ymm5
        vmovupd 32(%rax,%rdx,8), %ymm6
        vmulpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd (%r14,%rdx,8), %ymm5
        vmovupd 32(%r14,%rdx,8), %ymm6
        vmulpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm8, %ymm8
        vaddpd  %ymm6, %ymm9, %ymm9
        add     $8, %rdx
        cmp     %r11, %rdx
        jb      .L2b\@
.L2a\@:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm9, %ymm8, %ymm8
        mov     %rcx, %r11
        and     $-4, %r11
        cmp     %r11, %rdx
        jae     .L2c\@
        vmovupd (%rbx,%rdx,8), %ymm3
        vmovupd (%rax,%rdx,8), %ymm5
        vmovupd (%r14,%rdx,8), %ymm6
        vmulpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm3, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm8, %ymm8
        add     $4, %rdx
.L2c\@:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0
        vextractf128 $1, %ymm8, %xmm9
        vaddpd  %xmm9, %xmm8, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm7
        cmp     %rcx, %rdx
        jae     .L2e\@
.L2d\@:
        vmovsd  (%rbx,%rdx,8), %xmm3
        vmovsd  (%rax,%rdx,8), %xmm5
        vmovsd  (%r14,%rdx,8), %xmm6
        vmulsd  %xmm3, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm0, %xmm0
        vaddsd  %xmm6, %xmm7, %xmm7
        inc     %rdx
        cmp     %rcx, %rdx
        jb      .L2d\@
.L2e\@:
.endm

/* --------------------------------------------------------------- */
        .globl  cholesky
        .type   cholesky,@function
        .align  16
cholesky:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Lret0                  /* n <= 0 : nothing to do */

        mov     %rdi, %r9
        shl     $3, %r9                 /* r9 = row stride in bytes */
        lea     -1(%rdi), %r15          /* r15 = n-1 */
        xor     %r8d, %r8d              /* r8 = j */
        mov     %rsi, %r10              /* r10 = &A[j][0] */

.Ljloop:
        /* d = A[j][j] - sum_{k<j} A[j][k]^2 */
        mov     %r10, %rax
        mov     %r10, %rbx
        mov     %r8, %rcx
        DOT1
        vmovsd  (%r10,%r8,8), %xmm10
        vsubsd  %xmm0, %xmm10, %xmm10   /* d */
        vxorpd  %xmm12, %xmm12, %xmm12
        vcomisd %xmm12, %xmm10          /* d > 0 ? (unordered -> fail) */
        jbe     .Lfail

        vsqrtsd %xmm10, %xmm10, %xmm11  /* s = sqrt(d) */
        vmovsd  %xmm11, (%r10,%r8,8)

        /* rows i = j+1 .. n-1 */
        lea     1(%r8), %r12            /* i */
        lea     (%r10,%r9), %r13        /* &A[i][0] */

.Lipair:
        cmp     %r15, %r12              /* while i < n-1 : do two rows */
        jae     .Lisingle
        mov     %r13, %rax
        lea     (%r13,%r9), %r14
        mov     %r10, %rbx
        mov     %r8, %rcx
        DOT2
        vmovsd  (%r13,%r8,8), %xmm5
        vsubsd  %xmm0, %xmm5, %xmm5
        vdivsd  %xmm11, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%r8,8)
        vmovsd  (%r14,%r8,8), %xmm6
        vsubsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm11, %xmm6, %xmm6
        vmovsd  %xmm6, (%r14,%r8,8)
        lea     (%r13,%r9,2), %r13
        add     $2, %r12
        jmp     .Lipair

.Lisingle:
        cmp     %rdi, %r12
        jae     .Lnextj
        mov     %r13, %rax
        mov     %r10, %rbx
        mov     %r8, %rcx
        DOT1
        vmovsd  (%r13,%r8,8), %xmm5
        vsubsd  %xmm0, %xmm5, %xmm5
        vdivsd  %xmm11, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%r8,8)

.Lnextj:
        add     %r9, %r10
        inc     %r8
        cmp     %rdi, %r8
        jb      .Ljloop

.Lret0:
        xor     %eax, %eax
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

.Lfail:
        lea     1(%r8), %rax
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
