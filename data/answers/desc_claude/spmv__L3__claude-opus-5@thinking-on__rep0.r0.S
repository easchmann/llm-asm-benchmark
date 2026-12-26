/* call-id: 544808
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 * r8  = val,   r9  = x,     48(%rsp) = y (after 5 pushes)
 */

        .text
        .globl  spmv
        .type   spmv,@function
spmv:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14

        movq    48(%rsp), %r10          /* y */

        testq   %rdi, %rdi
        jle     .Ldone

        xorq    %r11, %r11              /* i = 0 */

/* ---------------- per-row loop ---------------- */
.Lrow:
        movq    (%rdx,%r11,8), %rax     /* j   = rowptr[i]   */
        movq    8(%rdx,%r11,8), %rbx    /* end = rowptr[i+1] */

        vxorpd  %xmm1, %xmm1, %xmm1     /* acc0 = 0 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* acc1 = 0 */

        movq    %rbx, %r12
        subq    %rax, %r12              /* remaining count */
        cmpq    $8, %r12
        jl      .Lcheck4

/* ------- main loop: 8 nonzeros per iteration ------- */
        .align  16
.Lvec8:
        vmovdqu (%rcx,%rax,8), %ymm2            /* col[j..j+3]   */
        vmovdqu 32(%rcx,%rax,8), %ymm7          /* col[j+4..j+7] */

        vpcmpeqd %ymm3, %ymm3, %ymm3            /* mask = all ones */
        vxorpd  %xmm4, %xmm4, %xmm4
        vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4  /* x[col[..]] */

        vpcmpeqd %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8
        vgatherqpd %ymm3, (%r9,%ymm7,8), %ymm8

        vmulpd  (%r8,%rax,8), %ymm4, %ymm4
        vmulpd  32(%r8,%rax,8), %ymm8, %ymm8

        vaddpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm8, %ymm6, %ymm6

        addq    $8, %rax
        movq    %rbx, %r12
        subq    %rax, %r12
        cmpq    $8, %r12
        jge     .Lvec8

.Lcheck4:
        vaddpd  %ymm6, %ymm1, %ymm1
        cmpq    $4, %r12
        jl      .Lhsum

/* ------- one block of 4 nonzeros ------- */
        vmovdqu (%rcx,%rax,8), %ymm2
        vpcmpeqd %ymm3, %ymm3, %ymm3
        vxorpd  %xmm4, %xmm4, %xmm4
        vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4
        vmulpd  (%r8,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $4, %rax

/* ------- horizontal reduction of ymm1 into xmm0 ------- */
.Lhsum:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0

/* ------- scalar tail (0..3 nonzeros, also empty rows) ------- */
.Lscalar:
        cmpq    %rbx, %rax
        jge     .Lstore
        movq    (%rcx,%rax,8), %r13             /* c = col[j] */
        vmovsd  (%r8,%rax,8), %xmm2             /* val[j]     */
        vmulsd  (%r9,%r13,8), %xmm2, %xmm2      /* * x[c]     */
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rax
        jmp     .Lscalar

.Lstore:
        vmovsd  %xmm0, (%r10,%r11,8)            /* y[i] = sum */
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow

.Ldone:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
