#include "harness_notes.txt"

        .text
        .p2align 4
        .globl  blend_product
        .type   blend_product, @function

/*
 * void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner);
 *
 * System V entry state:
 *   rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows,
 *   xmm1 = t, r8 = cols, r9 = inner
 *
 * Computes, column-major:
 *   P = s * U * V + t * P
 * element (i,j) of an r-row matrix sits at base[j*r + i].
 */

blend_product:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $88, %rsp               /* alignment: rsp == 0 mod 16 */

        /* ---- fixed state ---- */
        vmovsd  %xmm0, -48(%rbp)        /* s      */
        vmovsd  %xmm1, -56(%rbp)        /* t      */
        movq    %rdi, %r12              /* P      */
        movq    %rsi, %r13              /* U      */
        movq    %rdx, %r14              /* V      */
        movq    %rcx, %r15              /* rows   */
        movq    %r8,  %rbx              /* cols   */
        movq    %r9,  -80(%rbp)         /* inner  */

        leaq    (,%rcx,8), %rax         /* rows8  = rows*8   */
        movq    %rax, -64(%rbp)
        leaq    (,%r9,8), %rax          /* inner8 = inner*8  */
        movq    %rax, -72(%rbp)

        movq    %rcx, %rax
        andq    $-4, %rax
        movq    %rax, -88(%rbp)         /* rows_vec = rows & ~3 */
        movq    %r8, %rax
        andq    $-4, %rax
        movq    %rax, -96(%rbp)         /* cols_vec = cols & ~3 */

        /* =================================================================
         * main part: 4x4 tiles (vectorised over rows, 4 columns at a time)
         * ================================================================= */
        movq    $0, -104(%rbp)          /* jt = 0 */
.Ljloop:
        movq    -104(%rbp), %r10
        cmpq    %r10, -96(%rbp)         /* cols_vec ? jt  */
        jbe     .Ljloop_end

        movq    $0, -112(%rbp)          /* i8 = 0 (byte offset of tile rows) */
.Liloop:
        movq    -88(%rbp), %rax
        shlq    $3, %rax                /* rows_vec*8 */
        cmpq    %rax, -112(%rbp)
        jae     .Liloop_end

        /* ------------------ 4x4 tile kernel ------------------ */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulators */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        /* rdi = U + i8  (walks by rows8) */
        movq    -112(%rbp), %rdi
        addq    %r13, %rdi

        /* rsi..r8 = V columns jt..jt+3 (walk by 8) */
        movq    -104(%rbp), %rax
        imulq   -72(%rbp), %rax         /* jt*inner8 */
        addq    %r14, %rax
        movq    %rax, %rsi              /* pV0 */
        movq    -72(%rbp), %r11         /* inner8 */
        leaq    (%rsi,%r11), %rdx       /* pV1 */
        leaq    (%rdx,%r11), %rcx       /* pV2 */
        leaq    (%rcx,%r11), %r8        /* pV3 */

        /* r9 = P + jt*rows8 + i8 */
        movq    -104(%rbp), %rax
        imulq   -64(%rbp), %rax         /* jt*rows8 */
        addq    -112(%rbp), %rax
        addq    %r12, %rax
        movq    %rax, %r9
        movq    -64(%rbp), %r10         /* rows8 */
        movq    -80(%rbp), %rax         /* inner  */

        .p2align 4
.Lk44:
        vmovupd  (%rdi), %ymm8          /* U tile, 4 rows */
        vbroadcastsd (%rsi), %ymm9      /* V[k][j0] */
        vbroadcastsd (%rdx), %ymm10     /* V[k][j1] */
        vbroadcastsd (%rcx), %ymm11     /* V[k][j2] */
        vbroadcastsd (%r8),  %ymm12     /* V[k][j3] */

        vmulpd  %ymm9,  %ymm8, %ymm13
        vaddpd  %ymm0,  %ymm13, %ymm0
        vmulpd  %ymm10, %ymm8, %ymm14
        vaddpd  %ymm1,  %ymm14, %ymm1
        vmulpd  %ymm11, %ymm8, %ymm13
        vaddpd  %ymm2,  %ymm13, %ymm2
        vmulpd  %ymm12, %ymm8, %ymm14
        vaddpd  %ymm3,  %ymm14, %ymm3

        addq    %r10, %rdi              /* pU += rows8 */
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rax
        jnz     .Lk44

        /* store: P = s*acc + t*P */
        vbroadcastsd -48(%rbp), %ymm15  /* s */
        vbroadcastsd -56(%rbp), %ymm14  /* t */

        vmovupd  (%r9), %ymm8
        vmulpd  %ymm8, %ymm14, %ymm8
        vmulpd  %ymm0, %ymm15, %ymm0
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)

        vmovupd  (%r9,%r10), %ymm8
        vmulpd  %ymm8, %ymm14, %ymm8
        vmulpd  %ymm1, %ymm15, %ymm1
        vaddpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%r9,%r10)

        leaq    (%r9,%r10,2), %rdi      /* column jt+2 */
        vmovupd  (%rdi), %ymm8
        vmulpd  %ymm8, %ymm14, %ymm8
        vmulpd  %ymm2, %ymm15, %ymm2
        vaddpd  %ymm8, %ymm2, %ymm2
        vmovupd %ymm2, (%rdi)

        leaq    (%r10,%r10,2), %rdi     /* 3*rows8 = column jt+3 */
        addq    %r9, %rdi
        vmovupd  (%rdi), %ymm8
        vmulpd  %ymm8, %ymm14, %ymm8
        vmulpd  %ymm3, %ymm15, %ymm3
        vaddpd  %ymm8, %ymm3, %ymm3
        vmovupd %ymm3, (%rdi)
        /* ---------------- end 4x4 tile kernel ---------------- */

        addq    $32, -112(%rbp)         /* i8 += 4*8 */
        jmp     .Liloop
.Liloop_end:
        addq    $4, -104(%rbp)          /* jt += 4 */
        jmp     .Ljloop
.Ljloop_end:

        /* =================================================================
         * tail rows (rows rows_vec..rows-1) for columns 0 .. cols_vec-1
         * ================================================================= */
        movq    -88(%rbp), %r10
        cmpq    %r15, %r10
        jae     .Ltailcols

        movq    $0, -120(%rbp)          /* j */
.Ls1_j:
        movq    -120(%rbp), %r11
        cmpq    %r11, -96(%rbp)         /* cols_vec ? j */
        jbe     .Ltailcols

        /* rdx = V + j*inner8 */
        movq    %r11, %rax
        imulq   -72(%rbp), %rax
        addq    %r14, %rax
        movq    %rax, %rdx

        movq    -88(%rbp), %r10         /* i */
.Ls1_i:
        cmpq    %r15, %r10
        jae     .Ls1_i_end

        leaq    (%r13,%r10,8), %rdi     /* U + i*8 */
        movq    %rdx, %rcx              /* V column */
        movq    -80(%rbp), %rax
        vxorpd  %xmm0, %xmm0, %xmm0
.Ls1_k:
        vmovsd  (%rdi), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    -64(%rbp), %rdi         /* pU += rows8 */
        addq    $8, %rcx
        decq    %rax
        jnz     .Ls1_k

        movq    -120(%rbp), %rax
        imulq   -64(%rbp), %rax         /* j*rows8 */
        addq    %r12, %rax
        leaq    (%rax,%r10,8), %rdi     /* P + j*rows8 + i*8 */
        vmovsd  (%rdi), %xmm1
        vmulsd  -56(%rbp), %xmm1, %xmm1
        vmulsd  -48(%rbp), %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        incq    %r10
        jmp     .Ls1_i
.Ls1_i_end:
        incq    -120(%rbp)
        jmp     .Ls1_j

        /* =================================================================
         * tail columns (cols cols_vec..cols-1), all rows
         * ================================================================= */
.Ltailcols:
        movq    -96(%rbp), %r11
        cmpq    %rbx, %r11
        jae     .Ldone

        movq    -96(%rbp), %r11
.Ls2_j:
        cmpq    %rbx, %r11
        jae     .Ldone

        /* rdx = V + j*inner8 */
        movq    %r11, %rax
        imulq   -72(%rbp), %rax
        addq    %r14, %rax
        movq    %rax, %rdx

        xorq    %r10, %r10              /* i = 0 */
.Ls2_i:
        cmpq    %r15, %r10
        jae     .Ls2_i_end

        leaq    (%r13,%r10,8), %rdi     /* U + i*8 */
        movq    %rdx, %rcx
        movq    -80(%rbp), %rax
        vxorpd  %xmm0, %xmm0, %xmm0
.Ls2_k:
        vmovsd  (%rdi), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    -64(%rbp), %rdi
        addq    $8, %rcx
        decq    %rax
        jnz     .Ls2_k

        movq    %r11, %rax
        imulq   -64(%rbp), %rax         /* j*rows8 */
        addq    %r12, %rax
        leaq    (%rax,%r10,8), %rdi
        vmovsd  (%rdi), %xmm1
        vmulsd  -56(%rbp), %xmm1, %xmm1
        vmulsd  -48(%rbp), %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        incq    %r10
        jmp     .Ls2_i
.Ls2_i_end:
        incq    %r11
        jmp     .Ls2_j

.Ldone:
        vzeroupper
        addq    $88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   blend_product, .-blend_product

        .section .note.GNU-stack, "", @progbits
