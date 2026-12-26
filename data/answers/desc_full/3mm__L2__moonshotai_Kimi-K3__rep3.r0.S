/* mm3: G = (A*B)*(C*D)
 *
 *   void mm3(long ni, long nj, long nk, long nl, long nm,
 *            double *E, const double *A, const double *B,
 *            double *F, const double *C, const double *D, double *G)
 *
 * System V AMD64:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
 *   stack:  A  B  F  C  D  G
 *
 * Strategy: three matrix multiplies, each computed as
 *   OUT[i][j] = sum_k X[i][k] * Y[k][j]
 * vectorized over the contiguous inner dimension (j), 16 columns per
 * pass with 4 independent ymm accumulators, then 4-wide, then scalar
 * remainder.  Per output element the additions happen in ascending k
 * order.
 */
    .text

/*
 * MATMUL MREG, NREG, KREG, XREG, YREG, OREG
 *   OUT (M x N) = X (M x K) * Y (K x N), all row-major.
 * Clobbers: rax, r10, r11, ymm0-ymm8, and frame slots
 *   0(%rsp)=i, 8(%rsp)=j, 16(%rsp)=Xrow, 24(%rsp)=OUTrow.
 * Parameter registers are preserved.
 */
.macro MATMUL MREG, NREG, KREG, XREG, YREG, OREG
    xor     %eax, %eax
    mov     %rax, 0(%rsp)           /* i = 0 */
    mov     \XREG, %rax
    mov     %rax, 16(%rsp)          /* Xrow = &X[0][0] */
    mov     \OREG, %rax
    mov     %rax, 24(%rsp)          /* OUTrow = &OUT[0][0] */
1:                                  /* for i in [0,M) */
    mov     0(%rsp), %rax
    cmp     \MREG, %rax
    jge     9f
    xor     %eax, %eax
    mov     %rax, 8(%rsp)           /* j = 0 */
2:                                  /* 16 columns per iteration */
    mov     8(%rsp), %r10           /* r10 = j */
    lea     16(%r10), %rax
    cmp     \NREG, %rax
    jg      3f                      /* fewer than 16 columns left */
    lea     (\YREG,%r10,8), %r10    /* yp = &Y[0][j] */
    mov     16(%rsp), %r11          /* xp = &X[i][0] */
    mov     \KREG, %rax             /* k counter */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    .p2align 4
4:                                  /* for k in [0,K) */
    vbroadcastsd (%r11), %ymm4      /* X[i][k] */
    vmovupd (%r10), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 32(%r10), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd 64(%r10), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmovupd 96(%r10), %ymm8
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    add     $8, %r11                /* xp++ */
    lea     (%r10,\NREG,8), %r10    /* yp += N (next row of Y) */
    sub     $1, %rax
    jne     4b
    mov     24(%rsp), %r11          /* OUTrow */
    mov     8(%rsp), %r10           /* j */
    vmovupd %ymm0, (%r11,%r10,8)
    vmovupd %ymm1, 32(%r11,%r10,8)
    vmovupd %ymm2, 64(%r11,%r10,8)
    vmovupd %ymm3, 96(%r11,%r10,8)
    add     $16, %r10
    mov     %r10, 8(%rsp)
    jmp     2b
3:                                  /* 4 columns per iteration */
    mov     8(%rsp), %r10
    lea     4(%r10), %rax
    cmp     \NREG, %rax
    jg      5f
    lea     (\YREG,%r10,8), %r10
    mov     16(%rsp), %r11
    mov     \KREG, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
    .p2align 4
6:
    vbroadcastsd (%r11), %ymm4
    vmovupd (%r10), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $8, %r11
    lea     (%r10,\NREG,8), %r10
    sub     $1, %rax
    jne     6b
    mov     24(%rsp), %r11
    mov     8(%rsp), %r10
    vmovupd %ymm0, (%r11,%r10,8)
    add     $4, %r10
    mov     %r10, 8(%rsp)
    jmp     3b
5:                                  /* scalar remainder columns */
    mov     8(%rsp), %r10
    cmp     \NREG, %r10
    jge     7f
    lea     (\YREG,%r10,8), %r10
    mov     16(%rsp), %r11
    mov     \KREG, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    .p2align 4
8:
    vmovsd  (%r11), %xmm1
    vmulsd  (%r10), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r11
    lea     (%r10,\NREG,8), %r10
    sub     $1, %rax
    jne     8b
    mov     24(%rsp), %r11
    mov     8(%rsp), %r10
    vmovsd  %xmm0, (%r11,%r10,8)
    add     $1, %r10
    mov     %r10, 8(%rsp)
    jmp     5b
7:                                  /* advance to next row of X and OUT */
    mov     16(%rsp), %rax
    lea     (%rax,\KREG,8), %rax    /* Xrow += K */
    mov     %rax, 16(%rsp)
    mov     24(%rsp), %rax
    lea     (%rax,\NREG,8), %rax    /* OUTrow += N */
    mov     %rax, 24(%rsp)
    addq    $1, 0(%rsp)             /* i++ */
    jmp     1b
9:
.endm

    .p2align 4
    .globl mm3
    .type mm3, @function
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp               /* local frame: i, j, Xrow, OUTrow */

    mov     88(%rsp), %rbx          /* A */
    mov     96(%rsp), %rbp          /* B */
    mov     104(%rsp), %r12         /* F */
    mov     112(%rsp), %r13         /* C */
    mov     120(%rsp), %r14         /* D */
    mov     128(%rsp), %r15         /* G */

    /* E = A*B : M=ni, N=nj, K=nk, X=A, Y=B, OUT=E */
    MATMUL  %rdi, %rsi, %rdx, %rbx, %rbp, %r9

    /* F = C*D : M=nj, N=nl, K=nm, X=C, Y=D, OUT=F */
    MATMUL  %rsi, %rcx, %r8, %r13, %r14, %r12

    /* G = E*F : M=ni, N=nl, K=nj, X=E, Y=F, OUT=G */
    MATMUL  %rdi, %rcx, %rsi, %r9, %r12, %r15

    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
