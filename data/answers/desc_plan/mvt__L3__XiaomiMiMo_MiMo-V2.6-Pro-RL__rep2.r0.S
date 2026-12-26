/*
 *  mvt — fused  x1 += A * y_1  and  x2 += A^T * y_2
 *
 *  System V AMD64:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *  A is n x n, row-major.  Leaf function, no calls, AVX only (no AVX2/AVX-512).
 */
        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %rbp                 /* alignment pad only */
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12           /* r12 = n                     */
        movq    %rdx, %rbx           /* rbx = x2 base               */
        movq    %rdi, %r13
        shlq    $3, %r13             /* r13 = 8*n  = A row stride   */
        movq    %r9,  %r14           /* r14 = A row pointer         */
        movq    %rsi, %r15           /* r15 = &x1[i]                */
        /*  rcx = y_1 base (kept),  r8 = &y_2[i] (advanced)          */
        movq    %rdi, %rdx           /* rdx = outer row counter     */

        .p2align 4
.Lrow:
        testq   %rdx, %rdx
        jz      .Ldone

        /* y_2[i] broadcast into the 4 lanes of ymm8 (AVX broadcast from memory) */
        vbroadcastsd (%r8), %ymm8

        vxorpd  %ymm0, %ymm0, %ymm0  /* dot-product accumulators    */
        vxorpd  %ymm1, %ymm1, %ymm1
        vmovsd  (%r15), %xmm14       /* scalar sum starts at x1[i]  */

        movq    %rcx, %rdi           /* y_1 cursor                  */
        movq    %r14, %rax           /* A row cursor                */
        movq    %rbx, %r11           /* x2 cursor                   */
        movq    %r12, %r10
        shrq    $3, %r10             /* vector chunks = n >> 3      */
        jz      .Lvdone

        .p2align 4
.Lvloop:
        vmovupd (%rax),        %ymm2 /* A[i][j .. j+3]              */
        vmovupd 32(%rax),      %ymm3 /* A[i][j+4 .. j+7]            */
        vmovupd (%rdi),        %ymm4 /* y_1[j .. j+3]               */
        vmovupd 32(%rdi),      %ymm5 /* y_1[j+4 .. j+7]             */

        vmulpd  %ymm2, %ymm4, %ymm9
        vaddpd  %ymm0, %ymm9, %ymm0
        vmulpd  %ymm3, %ymm5, %ymm10
        vaddpd  %ymm1, %ymm10, %ymm1

        vmovupd (%r11),        %ymm6 /* x2[j .. j+3]                */
        vmovupd 32(%r11),      %ymm7 /* x2[j+4 .. j+7]              */
        vmulpd  %ymm2, %ymm8, %ymm2  /* y_2[i] * A[i][j .. j+3]     */
        vmulpd  %ymm3, %ymm8, %ymm3  /* y_2[i] * A[i][j+4 .. j+7]   */
        vaddpd  %ymm6, %ymm2, %ymm6
        vaddpd  %ymm7, %ymm3, %ymm7
        vmovupd %ymm6, (%r11)
        vmovupd %ymm7, 32(%r11)

        addq    $64, %rax
        addq    $64, %rdi
        addq    $64, %r11
        decq    %r10
        jnz     .Lvloop

.Lvdone:
        /* horizontal sum of the vector part of the row dot product */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm12
        vaddpd  %xmm12, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm12
        vaddsd  %xmm12, %xmm14, %xmm14

        /* scalar tail : j = (n & ~7) .. n-1  (0..7 elements) */
        movq    %r12, %r10
        andl    $7, %r10d
        jz      .Ltaildone
.Ltail:
        vmovsd  (%rax), %xmm9        /* a = A[i][j]                 */
        vmovsd  (%rdi), %xmm10       /* y_1[j]                      */
        vmulsd  %xmm9, %xmm10, %xmm11
        vaddsd  %xmm11, %xmm14, %xmm14
        vmulsd  %xmm9, %xmm8, %xmm11 /* y_2[i] * a                  */
        vmovsd  (%r11), %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12
        vmovsd  %xmm12, (%r11)
        addq    $8, %rax
        addq    $8, %rdi
        addq    $8, %r11
        decq    %r10
        jnz     .Ltail

.Ltaildone:
        vmovsd  %xmm14, (%r15)       /* x1[i] = old + row dot       */

        addq    $8,   %r15           /* next x1 element             */
        addq    %r13, %r14           /* next A row                  */
        addq    $8,   %r8            /* next y_2 element            */
        decq    %rdx
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mvt, .-mvt
