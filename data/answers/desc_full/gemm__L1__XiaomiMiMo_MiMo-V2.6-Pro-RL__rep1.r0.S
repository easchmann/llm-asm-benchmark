/*
 *   void gemm(long ni, long nj, long nk,
 *             double alpha, double beta,
 *             double *C, const double *A, const double *B);
 *
 *   C := beta * C + alpha * (A * B)
 *
 *   Row-major layout:  A is ni x nk, B is nk x nj, C is ni x nj,
 *   element (i,j) of a matrix with "c" columns sits at offset 8*(i*c + j).
 *
 *   System V AMD64 ABI at entry:
 *     rdi = ni,  rsi = nj,  rdx = nk
 *     xmm0 = alpha,  xmm1 = beta
 *     rcx  = C,  r8 = A,  r9 = B
 *
 *   Register map:
 *     r12 = 8*nj  (row stride of B and C)
 *     r14 = 8*nk  (row stride of A)
 *     r13 = nk    (number of k to process)
 *     r15 = pointer to the current row of C
 *     rbx = pointer to the current row of A
 *     rbp = base pointer of B
 *     rdi = number of rows of C still to do
 *     ymm14 = alpha broadcast over 4 doubles
 *     ymm15 = beta  broadcast over 4 doubles
 *     rax, rcx, rdx, rsi, r8, r9, r10, r11 = scratch
 *
 *   No external calls, SSE2/AVX only, no FMA (so the results are exactly
 *   the same as the reference "c += (alpha*a)*b" sequence).
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        vmovsd  %xmm0, (%rsp)              /* save alpha */
        vmovsd  %xmm1, 8(%rsp)             /* save beta  */
        vbroadcastsd (%rsp), %ymm14        /* ymm14 = alpha|alpha|alpha|alpha */
        vbroadcastsd 8(%rsp), %ymm15       /* ymm15 = beta|beta|beta|beta     */
        addq    $16, %rsp

        movq    %rsi, %r12
        shlq    $3, %r12                   /* r12 = 8*nj : row stride of B and C */
        movq    %rdx, %r14
        shlq    $3, %r14                   /* r14 = 8*nk : row stride of A       */
        movq    %rdx, %r13                 /* r13 = nk                          */
        movq    %rcx, %r15                 /* r15 = C row pointer               */
        movq    %r8,  %rbx                 /* rbx = A row pointer               */
        movq    %r9,  %rbp                 /* rbp = B base pointer              */
        /* rdi = number of rows of C remaining */

/* ------------------------------------------------------------------ */
.Lrow:
        testq   %rdi, %rdi
        jz      .Ldone

        /* ---------- C[i][:] = beta * C[i][:] ---------- */
        movq    %r12, %rcx
        shrq    $6, %rcx                   /* rcx = nj / 8   (8 doubles per pass) */
        movq    %r12, %r9
        andq    $63, %r9
        shrq    $5, %r9                    /* r9 = 1 if (nj % 8) >= 4            */
        movq    %r12, %r11
        andq    $31, %r11
        shrq    $3, %r11                   /* r11 = nj % 4  (scalar tail)        */
        movq    %r15, %rax

        testq   %rcx, %rcx
        jz      .Lscl.x8.end
        .p2align 4
.Lscl.x8:
        vmovupd (%rax), %ymm0
        vmovupd 32(%rax), %ymm1
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rax
        decq    %rcx
        jnz     .Lscl.x8
.Lscl.x8.end:
        testq   %r9, %r9
        jz      .Lscl.tail
        vmovupd (%rax), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
.Lscl.tail:
        testq   %r11, %r11
        jz      .Lscl.end
        .p2align 4
.Lscl.one:
        vmulsd  (%rax), %xmm15, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %r11
        jnz     .Lscl.one
.Lscl.end:

        /* ---------- C[i][:] += alpha*A[i][k]*B[k][:]  for k = 0 .. nk-1 ---------- */
        movq    %rbp, %r8                  /* r8  = running row pointer of B */
        movq    %rbx, %rsi                 /* rsi = running element ptr of A */
        movq    %r13, %r10                 /* r10 = k counter               */
        .p2align 4
.Lk:
        testq   %r10, %r10
        jz      .Lk.end

        /* t = alpha * A[i][k] , broadcast over 4 lanes */
        vbroadcastsd (%rsi), %ymm13
        vmulpd  %ymm14, %ymm13, %ymm13

        movq    %r12, %rcx
        shrq    $6, %rcx                   /* blocks of 8 doubles  */
        movq    %r12, %r9
        andq    $63, %r9
        shrq    $5, %r9                    /* one block of 4 doubles ? */
        movq    %r12, %r11
        andq    $31, %r11
        shrq    $3, %r11                   /* 0..3 scalar tail */

        movq    %r15, %rax                 /* C row pointer */
        movq    %r8,  %rdx                 /* B row pointer */

        testq   %rcx, %rcx
        jz      .Lacc.x8.end
        .p2align 4
.Lacc.x8:
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd (%rax), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)

        vmovupd 32(%rdx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd 32(%rax), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rax)

        addq    $64, %rax
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lacc.x8
.Lacc.x8.end:
        testq   %r9, %r9
        jz      .Lacc.tail
        vmovupd (%rdx), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd (%rax), %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rdx
.Lacc.tail:
        testq   %r11, %r11
        jz      .Lacc.end
        .p2align 4
.Lacc.one:
        vmulsd  (%rdx), %xmm13, %xmm0
        vmovsd  (%rax), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r11
        jnz     .Lacc.one
.Lacc.end:

        addq    $8, %rsi                   /* next k of A(i,k) */
        addq    %r12, %r8                  /* next row of B    */
        decq    %r10
        jmp     .Lk
.Lk.end:

        addq    %r12, %r15                 /* next row of C */
        addq    %r14, %rbx                 /* next row of A */
        decq    %rdi
        jmp     .Lrow

/* ------------------------------------------------------------------ */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
