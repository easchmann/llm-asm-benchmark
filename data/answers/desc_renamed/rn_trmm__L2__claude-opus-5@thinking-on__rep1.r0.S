        .text
        .globl  tri_left_apply
        .type   tri_left_apply, @function

/* void tri_left_apply(double *X, long cols, const double *L,
                       double factor, long dim)
   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim          */

tri_left_apply:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %r8               /* dim                     */
        movq    %rsi, %r11              /* columns remaining       */
        testq   %r8, %r8
        jle     .Ldone
        testq   %r11, %r11
        jle     .Ldone

        leaq    0(,%r8,8), %r9          /* column stride in bytes  */
        leaq    (%r9,%r9,2), %r14       /* 3 * column stride       */
        vbroadcastsd %xmm0, %ymm15      /* factor in all lanes     */
        movq    %rdi, %r10              /* current block base      */

        cmpq    $4, %r11
        jl      .Lcol1_check

/* ======================= 4 columns at a time ====================== */
.Lblk4:
        xorq    %rbx, %rbx              /* i = 0                   */
        movq    %rdx, %r12              /* L column i base         */
.Lb4_row:
        movq    %r8, %r13
        subq    %rbx, %r13
        decq    %r13                    /* n = dim - 1 - i         */

        leaq    8(,%rbx,8), %rdi        /* (i+1)*8                 */
        leaq    (%r12,%rdi), %rax       /* p = &L[i*dim + i+1]     */
        leaq    (%r10,%rdi), %rcx       /* q = &X[i+1] (col 0)     */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r13, %r15
        subq    $4, %r15
        jb      .Lb4_tail
.Lb4_vec:
        vmovupd (%rax), %ymm4
        vmovupd (%rcx), %ymm5
        vmovupd (%rcx,%r9), %ymm6
        vmovupd (%rcx,%r9,2), %ymm7
        vmovupd (%rcx,%r14), %ymm8
        vmulpd  %ymm4, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %r15
        jae     .Lb4_vec
.Lb4_tail:
        addq    $4, %r15                /* leftover 0..3           */

        /* horizontal reductions */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        vextractf128 $1, %ymm1, %xmm4
        vaddpd  %xmm4, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        testq   %r15, %r15
        jz      .Lb4_fin
.Lb4_sc:
        vmovsd  (%rax), %xmm4
        vmovsd  (%rcx), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vmovsd  (%rcx,%r9), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1
        vmovsd  (%rcx,%r9,2), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rcx,%r14), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r15
        jnz     .Lb4_sc
.Lb4_fin:
        leaq    (%r10,%rbx,8), %rdi     /* &X[i] of column 0       */
        vaddsd  (%rdi), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        vaddsd  (%rdi,%r9), %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%r9)
        vaddsd  (%rdi,%r9,2), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi,%r9,2)
        vaddsd  (%rdi,%r14), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi,%r14)

        addq    %r9, %r12               /* next column of L        */
        incq    %rbx
        cmpq    %r8, %rbx
        jb      .Lb4_row

        addq    %r14, %r10              /* advance X by 4 columns  */
        addq    %r9, %r10
        subq    $4, %r11
        cmpq    $4, %r11
        jge     .Lblk4

/* ====================== remaining single columns =================== */
.Lcol1_check:
        testq   %r11, %r11
        jz      .Ldone
.Lcol1:
        xorq    %rbx, %rbx
        movq    %rdx, %r12
.Lc1_row:
        movq    %r8, %r13
        subq    %rbx, %r13
        decq    %r13                    /* n = dim - 1 - i         */

        leaq    8(,%rbx,8), %rdi
        leaq    (%r12,%rdi), %rax       /* p                       */
        leaq    (%r10,%rdi), %rcx       /* q                       */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

        movq    %r13, %r15
        subq    $8, %r15
        jb      .Lc1_v4
.Lc1_v8:
        vmovupd (%rax), %ymm2
        vmovupd 32(%rax), %ymm3
        vmovupd (%rcx), %ymm4
        vmovupd 32(%rcx), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rax
        addq    $64, %rcx
        subq    $8, %r15
        jae     .Lc1_v8
.Lc1_v4:
        addq    $8, %r15                /* leftover 0..7           */
        cmpq    $4, %r15
        jb      .Lc1_red
        vmovupd (%rax), %ymm2
        vmovupd (%rcx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %r15
.Lc1_red:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        testq   %r15, %r15
        jz      .Lc1_fin
.Lc1_sc:
        vmovsd  (%rax), %xmm2
        vmovsd  (%rcx), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rax
        addq    $8, %rcx
        decq    %r15
        jnz     .Lc1_sc
.Lc1_fin:
        leaq    (%r10,%rbx,8), %rdi
        vaddsd  (%rdi), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        addq    %r9, %r12
        incq    %rbx
        cmpq    %r8, %rbx
        jb      .Lc1_row

        addq    %r9, %r10
        decq    %r11
        jnz     .Lcol1

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   tri_left_apply, .-tri_left_apply
        .section .note.GNU-stack,"",@progbits
