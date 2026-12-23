/* mm3.S -- chained matrix products with plain AVX (256-bit), row-major layout:
 *
 *     E = A (ni x nk) * B (nk x nj)
 *     F = C (nj x nm) * D (nm x nl)
 *     G = E (ni x nj) * F (nj x nl)
 *
 * Every output element accumulates sum_k X[i][k]*Y[k][j] strictly in
 * ascending k order starting from 0.0, i.e. with the same rounding as a
 * naive scalar C loop.
 */

    .text
    .p2align 4

/*
 * Macro mm_mul: O = X(m x k) * Y(k x n), overwriting O (m x n).
 * register inputs:
 *   %rdi = m        (destroyed: row countdown)
 *   %rsi = k
 *   %rdx = n
 *   %r8  = &X[0][0] (advanced past the matrix)
 *   %r9  = &Y[0][0]
 *   %r10 = &O[0][0] (advanced past the matrix)
 * clobbers: %rax, %rbx, %rcx, %r11..%r15, xmm0-2, ymm0..ymm6
 */
.macro mm_mul
    mov    %rdx, %rax
    shl    $3, %rax                  /* %rax = 8*n = row stride of Y in bytes */

1:                                   /* ---------------- row loop ---------------- */
    mov    %rdx, %r15
    shr    $3, %r15                  /* number of 8-column chunks */
    mov    %rdx, %rcx
    shr    $2, %rcx
    and    $1, %rcx                  /* one extra 4-column block? */
    mov    %r10, %r11                /* %r11 = &O[i][0] */

4:                                   /* ------------- 8-column chunks ------------- */
    test   %r15, %r15
    jz     5f
    vxorpd %ymm0, %ymm0, %ymm0       /* accumulator, columns j   .. j+3 */
    vxorpd %ymm4, %ymm4, %ymm4       /* accumulator, columns j+4 .. j+7 */
    mov    %r8,  %r14                /* %r14 = &X[i][0] */
    mov    %r9,  %r12                /* %r12 = &Y[0][j] */
    mov    %rsi, %r13                /* k counter = k */
3:
    vbroadcastsd (%r14), %ymm1        /* a = X[i][k] */
    vmovupd (%r12), %ymm2             /* Y[k][j .. j+3] */
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vmovupd 32(%r12), %ymm5           /* Y[k][j+4 .. j+7] */
    vmulpd %ymm1, %ymm5, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    add    $8, %r14                  /* next X element */
    add    %rax, %r12                /* next Y row */
    dec    %r13
    jnz    3b
    vmovupd %ymm0, (%r11)
    vmovupd %ymm4, 32(%r11)
    add    $64, %r11
    dec    %r15
    jmp    4b

5:                                   /* ------------- one 4-column block ------------- */
    test   %rcx, %rcx
    jz     6f
    vxorpd %ymm0, %ymm0, %ymm0
    mov    %r8,  %r14
    mov    %r9,  %r12
    mov    %rsi, %r13
2:
    vbroadcastsd (%r14), %ymm1
    vmovupd (%r12), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add    $8, %r14
    add    %rax, %r12
    dec    %r13
    jnz    2b
    vmovupd %ymm0, (%r11)
    add    $32, %r11

6:                                   /* ------------- last (n & 3) columns, scalar ------------- */
    mov    %rdx, %r13
    and    $-4, %r13                 /* j = n & ~3 */
    mov    %r13, %rcx
7:
    cmp    %rdx, %rcx
    jae    8f
    vxorpd %xmm0, %xmm0, %xmm0       /* sum = 0.0 */
    xor    %ebx, %ebx                /* k = 0 */
9:
    cmp    %rsi, %rbx
    jae    0f
    vmovsd (%r8,%rbx,8), %xmm1        /* X[i][k] */
    mov    %rbx, %r12
    imul   %rdx, %r12
    add    %rcx, %r12                /* k*n + j */
    vmovsd (%r9,%r12,8), %xmm2        /* Y[k][j] */
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rbx
    jmp    9b
0:
    vmovsd %xmm0, (%r10,%rcx,8)       /* O[i][j] = sum */
    inc    %rcx
    jmp    7b

8:                                   /* ------------- advance to next row ------------- */
    lea    (%r8,%rsi,8), %r8         /* X row pointer += k */
    lea    (%r10,%rdx,8), %r10       /* O row pointer += n */
    dec    %rdi
    jnz    1b
.endm

/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * SysV arg registers: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
 * stack args at entry: A=8(%rsp) B=16 F=24 C=32 D=40 G=48
 */
    .globl mm3
    .type  mm3, @function
mm3:
    push   %rbp
    mov    %rsp, %rbp                /* stack args now: A=16(%rbp) B=24 F=32 C=40 D=48 G=56 */
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rdi                      /* ni -> -48(%rbp) */
    push   %rsi                      /* nj -> -56(%rbp) */
    push   %rdx                      /* nk -> -64(%rbp) */
    push   %rcx                      /* nl -> -72(%rbp) */
    push   %r8                       /* nm -> -80(%rbp) */
    push   %r9                       /* E  -> -88(%rbp) */

    /* ---- E = A(ni x nk) * B(nk x nj) ---- */
    mov    -48(%rbp), %rdi           /* m = ni */
    mov    -64(%rbp), %rsi           /* k = nk */
    mov    -56(%rbp), %rdx           /* n = nj */
    mov    16(%rbp), %r8             /* X = A */
    mov    24(%rbp), %r9             /* Y = B */
    mov    -88(%rbp), %r10           /* O = E */
    mm_mul

    /* ---- F = C(nj x nm) * D(nm x nl) ---- */
    mov    -56(%rbp), %rdi           /* m = nj */
    mov    -80(%rbp), %rsi           /* k = nm */
    mov    -72(%rbp), %rdx           /* n = nl */
    mov    40(%rbp), %r8             /* X = C */
    mov    48(%rbp), %r9             /* Y = D */
    mov    32(%rbp), %r10            /* O = F */
    mm_mul

    /* ---- G = E(ni x nj) * F(nj x nl) ---- */
    mov    -48(%rbp), %rdi           /* m = ni */
    mov    -56(%rbp), %rsi           /* k = nj */
    mov    -72(%rbp), %rdx           /* n = nl */
    mov    -88(%rbp), %r8            /* X = E */
    mov    32(%rbp), %r9             /* Y = F */
    mov    56(%rbp), %r10            /* O = G */
    mm_mul

    vzeroupper
    add    $48, %rsp                 /* drop spilled register arguments */
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
