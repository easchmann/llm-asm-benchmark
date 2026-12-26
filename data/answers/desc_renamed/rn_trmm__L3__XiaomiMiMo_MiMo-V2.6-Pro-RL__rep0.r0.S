        .text
        .globl  tri_left_apply
        .type   tri_left_apply, @function
tri_left_apply:
        /*
         *  X <- factor * (L^T * X)
         *
         *  entry:
         *      rdi  = X                (double *, dim x cols, column major)
         *      rsi  = cols             (long)
         *      rdx  = L                (const double *, dim x dim, column major)
         *      xmm0 = factor           (double)
         *      rcx  = dim              (long)
         *
         *  (L^T X)[i,j] = X[i,j] + sum_{k=i+1..dim-1} L[k,i] * X[k,j]
         *
         *  every column of X can be updated in place if the rows are visited
         *  in increasing order: row i only needs rows > i, which are still
         *  untouched at that moment.
         */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r12              /* L  base                                    */
        movq    %rcx, %r15              /* dim                                        */
        movq    %rsi, %r8               /* remaining columns                          */
        movq    %rdi, %rbp              /* pointer to X[i][j] (written by the loop)    */
        vmovapd %xmm0, %xmm12           /* factor                                     */

        testq   %r8, %r8
        jle     .Lexit
        testq   %r15, %r15
        jle     .Lexit

        leaq    8(,%r15,8), %r14        /* 8 * (dim + 1): advance of L pointer per row  */

        /* rbp ends up at the start of the next column when the row loop ends */

.Lcol_loop:                             /* a single column of X                        */
        leaq    8(%r12), %r13           /* points to L[0][1]                           */
        movq    %r15, %rbx
        decq    %rbx                    /* n = dim - i - 1                             */

.Lrow_loop:                             /* row i of the current column                  */
        vmovsd  (%rbp), %xmm14          /* x[i][j]                                     */
        testq   %rbx, %rbx
        jle     .Lstore_row             /* column i of L has nothing below the diagonal */

        /* --- dot product over L[i][i+1 ... dim-1] and X[i+1 ... dim-1][j] --- */
        movq    %rbp, %rdi
        addq    $8, %rdi                /* pointer to x[i+1][j]                        */
        movq    %r13, %rsi              /* pointer to L[i][i+1]                        */
        movq    %rbx, %rcx              /* number of elements                          */

        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm15, %ymm15, %ymm15  /* accumulator for the scalar remainder        */

        cmpq    $4, %rcx
        jl      .Lrem4

.Lmain16:                               /* 16 elements with 4 accumulators             */
        cmpq    $16, %rcx
        jl      .Lrem8
        vmovupd (%rdi), %ymm4
        vmovupd 32(%rdi), %ymm5
        vmovupd 64(%rdi), %ymm6
        vmovupd 96(%rdi), %ymm7
        vmovupd (%rsi), %ymm8
        vmovupd 32(%rsi), %ymm9
        vmovupd 64(%rsi), %ymm10
        vmovupd 96(%rsi), %ymm11
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm5, %ymm5
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rdi
        addq    $128, %rsi
        subq    $16, %rcx
        jmp     .Lmain16

.Lrem8:                                 /* 8 ... 15 elements                          */
        cmpq    $8, %rcx
        jl      .Lrem4
        vmovupd (%rdi), %ymm4
        vmovupd 32(%rdi), %ymm5
        vmovupd (%rsi), %ymm8
        vmovupd 32(%rsi), %ymm9
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %rdi
        addq    $64, %rsi
        subq    $8, %rcx

.Lrem4:                                 /* blocks of 4 elements                       */
        cmpq    $4, %rcx
        jl      .Lsc
        vmovupd (%rdi), %ymm4
        vmovupd (%rsi), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
        jmp     .Lrem4

.Lsc:                                   /* 0 ... 3 elements                           */
        testq   %rcx, %rcx
        jz      .Ldot_done
.Lsc_loop:
        vmovsd  (%rdi), %xmm5
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm15, %xmm15
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lsc_loop

.Ldot_done:                             /* horizontal reduction of the accumulators   */
        vaddpd      %ymm1, %ymm0, %ymm0
        vaddpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vhaddpd     %xmm0, %xmm0, %xmm0
        vaddsd      %xmm15, %xmm0, %xmm0
        vaddsd      %xmm14, %xmm0, %xmm14   /* add the diagonal term x[i][j]          */

.Lstore_row:
        vmulsd  %xmm12, %xmm14, %xmm14     /* multiply by factor                     */
        vmovsd  %xmm14, (%rbp)             /* store the result                       */
        addq    $8, %rbp                    /* next row in this column                */
        addq    %r14, %r13                  /* next column of L: L[i+1][i+1]          */
        decq    %rbx                        /* n == dim - i - 1 goes to -1 at the end  */
        jns     .Lrow_loop

        decq    %r8
        jnz     .Lcol_loop

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   tri_left_apply, .-tri_left_apply

        .section .note.GNU-stack,"",@progbits
