/* --------------------------------------------------------------------
 *  mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
 *
 *      tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]        (0<=i<ni, 0<=j<nj)
 *      D[i][j]   = beta  * D[i][j]
 *                  + sum_k tmp[i][k] * C[k][j]            (0<=i<ni, 0<=j<nl)
 *
 *  All matrices are row-major.  GNU assembler, AT&T syntax, x86-64 SysV.
 *  Only inline code: no function is ever called.
 *  Uses AVX / AVX2 (no AVX-512, no FMA).
 *
 *  System V argument registers:
 *      rdi = ni   rsi = nj   rdx = nk   rcx = nl
 *      xmm0 = alpha  xmm1 = beta
 *      r8  = tmp   r9 = A   16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
 *
 *  Register conventions of the helper macros (see below):
 *      rbx = element count,  r12 = destination,  r13 = source
 *      ymm8 = scalar replicated in all four double precision lanes
 *      clobbers: rax, rcx, ymm0..ymm7
 * ------------------------------------------------------------------ */

        .text

/* ---- dst[0..rbx) = 0.0 -------------------------------------------- */
        .macro  ZERO_ROW
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax
        movq    %rbx, %rcx
        shrq    $4, %rcx
        je      2f
1:
        vmovupd %ymm0,  0(%r12,%rax,8)
        vmovupd %ymm1, 32(%r12,%rax,8)
        vmovupd %ymm2, 64(%r12,%rax,8)
        vmovupd %ymm3, 96(%r12,%rax,8)
        addq    $16, %rax
        decq    %rcx
        jnz     1b
2:
        movq    %rbx, %rcx
        andq    $15, %rcx
        shrq    $2, %rcx
        je      3f
4:
        vmovupd %ymm0, 0(%r12,%rax,8)
        addq    $4, %rax
        decq    %rcx
        jnz     4b
3:
        movq    %rbx, %rcx
        andq    $3, %rcx
        je      6f
5:
        vmovsd  %xmm0, 0(%r12,%rax,8)
        addq    $1, %rax
        decq    %rcx
        jnz     5b
6:
        .endm

/* ---- dst[j] += s * src[j],  j = 0..rbx-1, s = ymm8[0] ------------- */
        .macro  AXPY_ROW
        xorq    %rax, %rax
        movq    %rbx, %rcx
        shrq    $4, %rcx
        je      2f
1:
        vmulpd    0(%r13,%rax,8), %ymm8, %ymm4
        vmulpd   32(%r13,%rax,8), %ymm8, %ymm5
        vmulpd   64(%r13,%rax,8), %ymm8, %ymm6
        vmulpd   96(%r13,%rax,8), %ymm8, %ymm7
        vaddpd    0(%r12,%rax,8), %ymm4, %ymm4
        vaddpd   32(%r12,%rax,8), %ymm5, %ymm5
        vaddpd   64(%r12,%rax,8), %ymm6, %ymm6
        vaddpd   96(%r12,%rax,8), %ymm7, %ymm7
        vmovupd %ymm4,   0(%r12,%rax,8)
        vmovupd %ymm5,  32(%r12,%rax,8)
        vmovupd %ymm6,  64(%r12,%rax,8)
        vmovupd %ymm7,  96(%r12,%rax,8)
        addq    $16, %rax
        decq    %rcx
        jnz     1b
2:
        movq    %rbx, %rcx
        andq    $15, %rcx
        shrq    $2, %rcx
        je      3f
4:
        vmulpd  (%r13,%rax,8), %ymm8, %ymm4
        vaddpd  (%r12,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r12,%rax,8)
        addq    $4, %rax
        decq    %rcx
        jnz     4b
3:
        movq    %rbx, %rcx
        andq    $3, %rcx
        je      6f
5:
        vmulsd  (%r13,%rax,8), %xmm8, %xmm4
        vaddsd  (%r12,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r12,%rax,8)
        addq    $1, %rax
        decq    %rcx
        jnz     5b
6:
        .endm

/* ---- dst[j] *= s,  j = 0..rbx-1, s = ymm8[0] --------------------- */
        .macro  SCALE_ROW
        xorq    %rax, %rax
        movq    %rbx, %rcx
        shrq    $4, %rcx
        je      2f
1:
        vmulpd    0(%r12,%rax,8), %ymm8, %ymm4
        vmulpd   32(%r12,%rax,8), %ymm8, %ymm5
        vmulpd   64(%r12,%rax,8), %ymm8, %ymm6
        vmulpd   96(%r12,%rax,8), %ymm8, %ymm7
        vmovupd %ymm4,   0(%r12,%rax,8)
        vmovupd %ymm5,  32(%r12,%rax,8)
        vmovupd %ymm6,  64(%r12,%rax,8)
        vmovupd %ymm7,  96(%r12,%rax,8)
        addq    $16, %rax
        decq    %rcx
        jnz     1b
2:
        movq    %rbx, %rcx
        andq    $15, %rcx
        shrq    $2, %rcx
        je      3f
4:
        vmulpd  (%r12,%rax,8), %ymm8, %ymm4
        vmovupd %ymm4, (%r12,%rax,8)
        addq    $4, %rax
        decq    %rcx
        jnz     4b
3:
        movq    %rbx, %rcx
        andq    $3, %rcx
        je      6f
5:
        vmulsd  (%r12,%rax,8), %xmm8, %xmm4
        vmovsd  %xmm4, (%r12,%rax,8)
        addq    $1, %rax
        decq    %rcx
        jnz     5b
6:
        .endm


        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- argument set-up ---------------------------------- */
        movq    %rdi, %r14              /* r14 = ni                  */
        movq    %rsi, %r15              /* r15 = nj                  */
        movq    %rdx, %rdi              /* rdi = nk                  */
        movq    %r8,  %rdx              /* rdx = tmp base            */
        movq    %rcx, %r8               /* r8  = nl                  */
        vmovapd %xmm0, %xmm14           /* xmm14 = alpha             */
        vmovapd %xmm1, %xmm15           /* xmm15 = beta              */
        /* r9 is A (row pointer)                                  */
        movq    16(%rbp), %rsi          /* rsi = B base              */
        movq    %rsi, %r13              /* r13 = B row pointer       */
        movq    %rdx, %r12              /* r12 = tmp row pointer     */
        movq    %rdi, %rax              /* nk                        */
        imulq   %r15, %rax              /* nk * nj                   */
        leaq    (%rsi,%rax,8), %r11     /* r11 = one past end of B   */
        xorq    %r10, %r10              /* i = 0                     */

/* ==================================================================
 *  Phase 1:  tmp row i  =  alpha * (A[i][*] * B)
 *  loop order i, k, j  ->  B and tmp rows are streamed
 * ================================================================ */
.Lp1_i:
        cmpq    %r14, %r10
        jge     .Lp1_done

        movq    %r15, %rbx              /* nj doubles                */
        ZERO_ROW                        /* tmp[i][*] = 0             */

.Lp1_k:
        cmpq    %r11, %r13              /* reached end of B?         */
        jge     .Lp1_kdone

        vbroadcastsd (%r9), %ymm8       /* ymm8 = A[i][k]            */
        AXPY_ROW                        /* tmp[i][*] += A[i][k]*B[k] */

        addq    $8, %r9                 /* next element of A[i]      */
        leaq    (%r13,%r15,8), %r13     /* next row of B             */
        jmp     .Lp1_k
.Lp1_kdone:

        vbroadcastsd %xmm14, %ymm8      /* ymm8 = alpha              */
        movq    %r15, %rbx
        SCALE_ROW                       /* tmp[i][*] *= alpha        */

        leaq    (%r12,%r15,8), %r12     /* next row of tmp           */
        movq    %rsi, %r13              /* restart B row pointer     */
        incq    %r10
        jmp     .Lp1_i
.Lp1_done:

/* ==================================================================
 *  Phase 2:  D row i  =  beta * D[i][*]  +  sum_k tmp[i][k] * C[k]
 *  loop order i, k, j  ->  C and D rows are streamed
 * ================================================================ */
        movq    24(%rbp), %rdi          /* rdi = C base              */
        movq    32(%rbp), %r12          /* r12 = D row pointer       */
        movq    %rdi, %r13              /* r13 = C row pointer       */
        movq    %rdx, %r9               /* r9  = tmp row pointer     */
        xorq    %r10, %r10              /* i = 0                     */

.Lp2_i:
        cmpq    %r14, %r10
        jge     .Lp2_done

        vbroadcastsd %xmm15, %ymm8      /* ymm8 = beta               */
        movq    %r8, %rbx               /* nl doubles                */
        SCALE_ROW                       /* D[i][*] *= beta           */

        movq    %r15, %r11              /* k counter = nj            */

.Lp2_k:
        testq   %r11, %r11
        jz      .Lp2_kdone

        vbroadcastsd (%r9), %ymm8       /* ymm8 = tmp[i][k]          */
        AXPY_ROW                        /* D[i][*] += tmp[i][k]*C[k] */

        addq    $8, %r9                 /* next element of tmp[i]    */
        leaq    (%r13,%r8,8), %r13      /* next row of C             */
        decq    %r11
        jmp     .Lp2_k
.Lp2_kdone:

        leaq    (%r12,%r8,8), %r12      /* next row of D             */
        movq    %rdi, %r13              /* restart C row pointer     */
        incq    %r10
        jmp     .Lp2_i
.Lp2_done:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
