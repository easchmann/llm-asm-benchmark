/*
 *  void blend_product(double *P, const double *U, double s,
 *                     const double *V, long rows,
 *                     double t, long cols, long inner);
 *
 *  All matrices are column-major:  A(i,j) = A[j*rows + i]
 *      U : rows x inner
 *      V : inner x cols
 *      P : rows x cols        (read / written)
 *
 *  Computes:   P = t*P + s*(U*V)
 *
 *  System V AMD64 register usage on entry:
 *      rdi = P         rsi = U         xmm0 = s
 *      rdx = V         rcx = rows      xmm1 = t
 *      r8  = cols      r9  = inner
 *
 *  Strategy
 *  --------
 *  Output columns are processed two at a time (one column when cols is odd).
 *  Rows are processed in blocks of four with a 4-rows x 2-columns AVX
 *  micro-kernel that keeps its accumulators in ymm registers and sums
 *  over k = 0 .. inner-1 in exactly the natural (scalar) order.
 *  The remaining (rows & 3) rows, which cannot be handled with full
 *  32-byte loads/stores, are finished with scalar code.
 *
 *  Memory layout inside the kernels (bytes):
 *      rows8  = rows*8   (r10) : step to the next element down a column
 *      inner8 = inner*8  (r15) : step to the next column of V
 */

        .text
        .globl  blend_product
        .type   blend_product, @function
blend_product:
        /* ---------------- prologue ---------------- */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $64, %rsp

        /* save the arguments that the kernels destroy
           0(%rsp)=P0  8(%rsp)=U0  16(%rsp)=V0
           24(%rsp)=rows  32(%rsp)=cols  40(%rsp)=rows&~3 (full 4-row count) */
        movq    %rdi,  0(%rsp)
        movq    %rsi,  8(%rsp)
        movq    %rdx, 16(%rsp)
        movq    %rcx, 24(%rsp)
        movq    %r8,  32(%rsp)
        movq    %rcx, %rax
        andq    $-4, %rax
        movq    %rax, 40(%rsp)

        /* constants: ymm15 = s, ymm14 = t ; xmm12 = s, xmm13 = t */
        vbroadcastsd %xmm0, %ymm15
        vbroadcastsd %xmm1, %ymm14
        vmovapd      %xmm0, %xmm12
        vmovapd      %xmm1, %xmm13

        /* column strides (in bytes) */
        leaq    (,%rcx,8), %r10           /* r10 = rows*8  */
        leaq    (,%r9,8),  %r15           /* r15 = inner*8 */

        /* running block pointers:  r12 = &P[0][jblock], r13 = &V[0][jblock] */
        movq     0(%rsp), %r12
        movq    16(%rsp), %r13

        /* no full 4-row block -> everything is done by the scalar tail */
        testq   %rax, %rax
        jz      .Lrow_tail

        /* ================= column loop ================= */
.Lcol_loop:
        cmpq    $2, %r8
        jl      .Lcol_single

        /* ---------- two output columns (j , j+1) ---------- */
        movq    %r12, %rbx                /* p0 = &P[0][j]        */
        leaq    (%r12,%r10), %r14         /* p1 = &P[0][j+1]      */
        movq    8(%rsp), %rsi             /* up base = &U[0][0]   */
        movq    40(%rsp), %rdi            /* number of 4-row blocks */
        shrq    $2, %rdi

.Lrow2:
        vxorpd  %ymm0, %ymm0, %ymm0       /* acc for column j   */
        vxorpd  %ymm1, %ymm1, %ymm1       /* acc for column j+1 */
        movq    %r9, %rcx                 /* k counter = inner  */
        movq    %rsi, %r11                /* up  = &U[i][0]     */
        movq    %r13, %rax                /* vp0 = &V[0][j]     */
        leaq    (%r13,%r15), %rdx         /* vp1 = &V[0][j+1]   */

.Lk2:
        vmovupd      (%r11), %ymm2                    /* U[i..i+3][k] */
        vbroadcastsd (%rax), %ymm3                    /* V[k][j]      */
        vbroadcastsd (%rdx), %ymm4                    /* V[k][j+1]    */
        vmulpd  %ymm2, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    %r10, %r11                /* next k:  down U column */
        addq    $8, %rax                  /* next k:  down V column */
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lk2

        /* store  P = t*P + s*acc  for both columns */
        vmovupd (%rbx), %ymm5
        vmulpd  %ymm14, %ymm5, %ymm5          /* t*P    */
        vmulpd  %ymm15, %ymm0, %ymm2          /* s*acc  */
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd %ymm5, (%rbx)

        vmovupd (%r14), %ymm5
        vmulpd  %ymm14, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd %ymm5, (%r14)

        addq    $32, %rsi                 /* next 4 rows of U */
        addq    $32, %rbx                 /* next 4 rows of P */
        addq    $32, %r14
        decq    %rdi
        jnz     .Lrow2

        addq    %r10, %r12
        addq    %r10, %r12                /* pp += 2*rows8  */
        addq    %r15, %r13
        addq    %r15, %r13                /* vp += 2*inner8 */
        subq    $2, %r8
        jmp     .Lcol_loop

        /* ---------- a single remaining output column ---------- */
.Lcol_single:
        testq   %r8, %r8
        jz      .Lrow_tail

        movq    %r12, %rbx                /* p0 = &P[0][j]       */
        movq    8(%rsp), %rsi             /* up base             */
        movq    40(%rsp), %rdi
        shrq    $2, %rdi

.Lrow1:
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r9, %rcx
        movq    %rsi, %r11
        movq    %r13, %rax

.Lk1:
        vmovupd      (%r11), %ymm2
        vbroadcastsd (%rax), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %r10, %r11
        addq    $8, %rax
        decq    %rcx
        jnz     .Lk1

        vmovupd (%rbx), %ymm5
        vmulpd  %ymm14, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd %ymm5, (%rbx)

        addq    $32, %rsi
        addq    $32, %rbx
        decq    %rdi
        jnz     .Lrow1

        /* ============ scalar tail rows (rows & 3 of them) ============ */
.Lrow_tail:
        movq    24(%rsp), %rcx            /* rows        */
        movq    %rcx, %rax
        andq    $3, %rax                  /* ntail = rows & 3 */
        jz      .Ldone

        movq    40(%rsp), %rdx            /* full4 = rows & ~3 */
        movq     0(%rsp), %r12            /* P0 */
        movq     8(%rsp), %r13            /* U0 */
        leaq    (%r12,%rdx,8), %r12       /* &P[full4][0] */
        leaq    (%r13,%rdx,8), %r13       /* &U[full4][0] */
        movq    16(%rsp), %r14            /* V0 */
        movq    %rax, %rdi                /* row counter = ntail */

.Li_loop:
        movq    32(%rsp), %r11            /* column counter = cols */
        movq    %r12, %rbx                /* &P[i][0]              */
        movq    %r14, %r8                 /* &V[0][0] (column base)*/
.Lj_loop:
        vxorpd  %xmm5, %xmm5, %xmm5       /* acc = 0 */
        movq    %r13, %rsi                /* &U[i][0]  */
        movq    %r8,  %rdx                /* &V[0][j]  */
        movq    %r9,  %rcx                /* k counter */
.Lk_scalar:
        vmovsd  (%rsi), %xmm6
        vmulsd  (%rdx), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        addq    %r10, %rsi                /* next element of U column */
        addq    $8, %rdx                  /* next element of V column */
        decq    %rcx
        jnz     .Lk_scalar

        vmovsd  (%rbx), %xmm6             /* P[i][j]      */
        vmulsd  %xmm13, %xmm6, %xmm6      /* t*P          */
        vmulsd  %xmm12, %xmm5, %xmm5      /* s*acc        */
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%rbx)

        addq    %r10, %rbx                /* next output column */
        addq    %r15, %r8                 /* next V column      */
        decq    %r11
        jnz     .Lj_loop

        addq    $8, %r12                  /* next tail row */
        addq    $8, %r13
        decq    %rdi
        jnz     .Li_loop

        /* ---------------- epilogue ---------------- */
.Ldone:
        vzeroupper
        addq    $64, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   blend_product, .-blend_product

        .section .note.GNU-stack,"",@progbits
