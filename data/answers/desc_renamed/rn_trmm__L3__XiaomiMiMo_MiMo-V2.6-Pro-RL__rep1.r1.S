/*
 * tri_left_apply(double *X, long cols, const double *L, double factor, long dim)
 *
 *   X  is  dim x cols, column-major   (overwritten in place)
 *   L  is  dim x dim , column-major   (unit lower triangular: only entries
 *                                      (r,c) with r > c are used)
 *   computes:   X = factor * L^T * X
 *
 *   Element form (in place):
 *       out[i][j] = factor * ( X[i][j] + sum_{k=i+1}^{dim-1} L[k][i] * X[k][j] )
 *
 *   Rows are handled in increasing order, so that at the moment row i is
 *   written all rows k >= i are still untouched and therefore have their
 *   original contents: an identical in-place update is possible.
 *
 *   Four columns are processed at a time (so a column of L is read once per
 *   group); the remaining columns are done one at a time.  All loads are
 *   unaligned (vmovupd).
 *
 *   Register usage:
 *      rdi = X (constant)   rsi = cols (constant)
 *      rdx = L (constant)   rcx = dim (constant)   xmm15 = factor
 *      r12 = 8*dim (X column stride)
 *      rbp = 8*(dim+1) (step used to reach column i of L)
 *      r13 = end pointer of the current column region
 *      r15 = base address of the first column of the current group
 *      r14 = row index i
 *      rbx = pointer into the column i of L
 *      rax,r8..r11 = scratch (dot-product pointers and loop counter)
 */

        .text
        .globl  tri_left_apply
        .type   tri_left_apply, @function
tri_left_apply:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* keep factor: VEX-encoded vmovsd register-register needs 3 operands */
        vmovsd  %xmm0, %xmm0, %xmm15

        movq    %rcx, %r12
        shlq    $3, %r12                       /* r12 = 8*dim                 */

        leaq    1(%rcx), %rbp
        shlq    $3, %rbp                       /* rbp = 8*(dim+1)             */

        movq    %rsi, %rax
        andq    $-4, %rax                      /* columns in groups of 4      */
        imulq   %r12, %rax
        leaq    (%rdi, %rax, 1), %r13          /* end of 4-column panels      */

        movq    %rdi, %r15                     /* first column of the group   */

        .p2align 4
.Lpanel_loop:
        cmpq    %r13, %r15
        jge     .Ltail_setup

        xorq    %r14, %r14                     /* i = 0                       */

        .p2align 4
.Lrow_loop4:
        cmpq    %rcx, %r14
        jge     .Lpanel_done

        /* rbx = L + (i*dim + i + 1)  ->  &L[i+1][i] in column i              */
        movq    %rbp, %rbx
        imulq   %r14, %rbx
        leaq    8(%rdx, %rbx), %rbx

        /* p0..p3 : address of X[i+1] in the four columns                      */
        leaq    1(%r14), %r8
        leaq    (%r15, %r8, 8), %r8            /* p0                           */
        leaq    (%r8, %r12, 1), %r9            /* p1                           */
        leaq    (%r8, %r12, 2), %r10           /* p2                           */
        leaq    (%r10, %r12, 1), %r11          /* p3                           */

        movq    %rcx, %rax
        subq    %r14, %rax
        decq    %rax                           /* n = dim - i - 1              */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12

        .p2align 4
.Lvec4:
        cmpq    $4, %rax
        jl      .Lvec4_done
        vmovupd (%rbx), %ymm4
        addq    $32, %rbx
        vmovupd (%r8), %ymm5
        addq    $32, %r8
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd (%r9), %ymm5
        addq    $32, %r9
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd (%r10), %ymm5
        addq    $32, %r10
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%r11), %ymm5
        addq    $32, %r11
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        subq    $4, %rax
        jmp     .Lvec4

.Lvec4_done:
        testq   %rax, %rax
        jz      .Ltail4_done
.Ltail4:
        vmovsd  (%rbx), %xmm4
        addq    $8, %rbx
        vmovsd  (%r8), %xmm5
        addq    $8, %r8
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm9, %xmm9
        vmovsd  (%r9), %xmm5
        addq    $8, %r9
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm10, %xmm10
        vmovsd  (%r10), %xmm5
        addq    $8, %r10
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm11, %xmm11
        vmovsd  (%r11), %xmm5
        addq    $8, %r11
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm12, %xmm12
        decq    %rax
        jnz     .Ltail4

.Ltail4_done:
        vaddpd  %ymm9, %ymm0, %ymm0
        vaddpd  %ymm10, %ymm1, %ymm1
        vaddpd  %ymm11, %ymm2, %ymm2
        vaddpd  %ymm12, %ymm3, %ymm3

        /* destination addresses X[i][j0..j0+3]                               */
        leaq    (%r15, %r14, 8), %r8
        leaq    (%r8, %r12, 1), %r9
        leaq    (%r8, %r12, 2), %r10
        leaq    (%r10, %r12, 1), %r11

        /* column j0                                                           */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  (%r8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)

        /* column j0+1                                                         */
        vextractf128 $1, %ymm1, %xmm4
        vaddpd  %xmm1, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  (%r9), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vmovsd  %xmm5, (%r9)

        /* column j0+2                                                         */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm2, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  (%r10), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vmovsd  %xmm5, (%r10)

        /* column j0+3                                                         */
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %ymm3, %ymm3, %ymm3            /* dummy no-op-safe padding      */
        vaddpd  %xmm3, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  (%r11), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vmovsd  %xmm5, (%r11)

        incq    %r14
        jmp     .Lrow_loop4

.Lpanel_done:
        leaq    (%r15, %r12, 4), %r15          /* next group of 4 columns     */
        jmp     .Lpanel_loop

        /* ------------------------------------------------------------------ */
        /* remaining (1..3) columns, one column at a time                       */
        /* ------------------------------------------------------------------ */
.Ltail_setup:
        movq    %rsi, %rax
        imulq   %r12, %rax
        leaq    (%rdi, %rax, 1), %r13          /* end of all columns           */

        .p2align 4
.Lcol_loop:
        cmpq    %r13, %r15
        jge     .Ldone

        xorq    %r14, %r14                     /* i = 0                        */

        .p2align 4
.Lrow_loop1:
        cmpq    %rcx, %r14
        jge     .Lcol_done

        movq    %rbp, %rbx
        imulq   %r14, %rbx
        leaq    8(%rdx, %rbx), %rbx

        leaq    1(%r14), %r8
        leaq    (%r15, %r8, 8), %r8            /* p0                           */

        movq    %rcx, %rax
        subq    %r14, %rax
        decq    %rax                           /* n = dim - i - 1              */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm9, %ymm9, %ymm9

        .p2align 4
.Lvec1:
        cmpq    $4, %rax
        jl      .Lvec1_done
        vmovupd (%rbx), %ymm4
        addq    $32, %rbx
        vmovupd (%r8), %ymm5
        addq    $32, %r8
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        subq    $4, %rax
        jmp     .Lvec1

.Lvec1_done:
        testq   %rax, %rax
        jz      .Ltail1_done
.Ltail1:
        vmovsd  (%rbx), %xmm4
        addq    $8, %rbx
        vmovsd  (%r8), %xmm5
        addq    $8, %r8
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm9, %xmm9
        decq    %rax
        jnz     .Ltail1

.Ltail1_done:
        vaddpd  %ymm9, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        leaq    (%r15, %r14, 8), %r8
        vmovsd  (%r8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8)

        incq    %r14
        jmp     .Lrow_loop1

.Lcol_done:
        addq    %r12, %r15                     /* next column                  */
        jmp     .Lcol_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   tri_left_apply, .-tri_left_apply

        .section        .note.GNU-stack,"",@progbits
