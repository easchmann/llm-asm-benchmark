/* syrk: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k], for j <= i.
 * Computed as a row-by-row symmetric rank-m update with the dot products
 * vectorized (4 doubles per AVX register) and 4 output rows processed per
 * block. No FMA is required; only AVX/AVX2 broadcast + plain mul/add.
 */
    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A */
    mov  %rdi, %rbx              /* rbx = n                  */
    mov  %rsi, %r12              /* r12 = m                  */
    mov  %rdx, %r13              /* r13 = C                  */
    mov  %rcx, %r14              /* r14 = A                  */
    vbroadcastsd %xmm0, %ymm15   /* ymm lane0 = alpha        */
    vbroadcastsd %xmm1, %ymm14   /* ymm lane0 = beta         */

    xor  %r15, %r15              /* i = 0                    */
.Liloop:
    /* r10 = C + i*n*8   (byte address of C[i][0]) */
    mov  %r15, %rax
    imul %rbx, %rax
    shl  $3, %rax
    lea  (%r13,%rax), %r10

    /* r9 = number of full 4-wide j blocks = (i+1) >> 2 */
    lea  1(%r15), %rax
    shr  $2, %rax
    mov  %rax, %r9
    mov  %r14, %r11              /* r11 = current A row pointer (j = jb) */
    test %r9, %r9
    je   .Ljtail

.Lblk:
    /* rax = pAi = A + i*m*8 */
    mov  %r15, %rax
    imul %r12, %rax
    lea  (%r14,%rax,8), %rax
    mov  %r11, %rcx              /* pAj0 */
    lea  (%r11,%r12,8), %rdx     /* pAj1 */
    lea  (%rdx,%r12,8), %rsi     /* pAj2 */
    lea  (%rsi,%r12,8), %rdi     /* pAj3 */

    vpxor %ymm12, %ymm12, %ymm12 /* acc j0   */
    vpxor %ymm11, %ymm11, %ymm11 /* acc j0+1 */
    vpxor %ymm10, %ymm10, %ymm10 /* acc j0+2 */
    vpxor %ymm9,  %ymm9,  %ymm9  /* acc j0+3 */

    /* full vector k loop: (m & ~3) doubles */
    mov  %r12, %rbp
    and  $-4, %rbp
    shl  $3, %rbp
    test %rbp, %rbp
    je   .Lktail
.Lkvec:
    vmovupd (%rax), %ymm13       /* va  = A[i][k..k+3]   */
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  %ymm12, %ymm0, %ymm12
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm13, %ymm1, %ymm1
    vaddpd  %ymm11, %ymm1, %ymm11
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm13, %ymm2, %ymm2
    vaddpd  %ymm10, %ymm2, %ymm10
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm13, %ymm3, %ymm3
    vaddpd  %ymm9,  %ymm3, %ymm9
    add  $32, %rax
    add  $32, %rcx
    add  $32, %rdx
    add  $32, %rsi
    add  $32, %rdi
    sub  $32, %rbp
    jnz  .Lkvec

.Lktail:
    /* scalar remainder over k: m & 3 iterations, four lanes */
    vxorpd %xmm4, %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5
    vxorpd %xmm6, %xmm6, %xmm6
    vxorpd %xmm7, %xmm7, %xmm7
    mov  %r12, %r8
    and  $3, %r8
    je   .Lfin
.Lkscal:
    vmovsd (%rax), %xmm0         /* a = A[i][k] */
    vmovsd (%rcx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    vmovsd (%rdx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm5, %xmm5
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm6, %xmm6
    vmovsd (%rdi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm1, %xmm7, %xmm7
    add  $8, %rax
    add  $8, %rcx
    add  $8, %rdx
    add  $8, %rsi
    add  $8, %rdi
    dec  %r8
    jnz  .Lkscal

.Lfin:
    /* finish lane 0 : C[j0]   = C[j0]  *beta + alpha*dot          */
    vextractf128 $1, %ymm12, %xmm0
    vaddpd  %xmm12, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0 /* t = alpha*dot */
    vmovsd  (%r10), %xmm1        /* c */
    vmulsd  %xmm14, %xmm1, %xmm1 /* c*beta */
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    add  $8, %r10
    /* finish lane 1 */
    vextractf128 $1, %ymm11, %xmm0
    vaddpd  %xmm11, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    add  $8, %r10
    /* finish lane 2 */
    vextractf128 $1, %ymm10, %xmm0
    vaddpd  %xmm10, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    add  $8, %r10
    /* finish lane 3 */
    vextractf128 $1, %ymm9, %xmm0
    vaddpd  %xmm9, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%r10), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    add  $8, %r10

    /* advance 4 A rows; C pointer (r10) already advanced by the 4 lanes */
    mov  %r12, %rax
    shl  $5, %rax                /* 4 * m * 8 */
    add  %rax, %r11
    dec  %r9
    jnz  .Lblk

.Ljtail:
    /* scalar j remainder: (i+1) & 3 rows */
    lea  1(%r15), %rax
    and  $3, %rax
    mov  %rax, %rsi
    test %rsi, %rsi
    je   .Lnexti
.Ljloop:
    mov  %r15, %rax
    imul %r12, %rax
    lea  (%r14,%rax,8), %rax     /* pAi */
    mov  %r11, %rcx              /* pAj */
    vxorpd %xmm0, %xmm0, %xmm0   /* dot = 0 */
    mov  %r12, %rbp
.Ldot:
    vmovsd (%rax), %xmm1
    vmovsd (%rcx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add  $8, %rax
    add  $8, %rcx
    dec  %rbp
    jnz  .Ldot
    vmulsd %xmm15, %xmm0, %xmm0  /* t = alpha*dot */
    vmovsd (%r10), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1  /* c*beta */
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10)
    add  $8, %r10
    lea  (%r11,%r12,8), %r11     /* next A row */
    dec  %rsi
    jnz  .Ljloop

.Lnexti:
    inc  %r15
    cmp  %rbx, %r15
    jb   .Liloop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
