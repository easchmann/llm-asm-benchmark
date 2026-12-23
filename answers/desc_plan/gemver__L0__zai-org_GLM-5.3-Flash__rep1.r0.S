    .text
    .globl gemver
    .type  gemver, @function

/* void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
 * r8  = u2, r9 = v2, [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
 */
gemver:
    /* load stack arguments while rsp still points at the return address */
    mov  8(%rsp), %rbx        /* w  */
    mov  16(%rsp), %rbp       /* x  */
    mov  24(%rsp), %r12       /* y  */
    mov  32(%rsp), %r13       /* z  */
    mov  %r8, %r10            /* u2 */

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $40, %rsp            /* frame: A base, v1 base, v2 base, beta, alpha */

    mov  %rsi, 0(%rsp)        /* A base */
    mov  %rcx, 8(%rsp)        /* v1 base */
    mov  %r9, 16(%rsp)        /* v2 base */
    vmovsd %xmm1, 24(%rsp)    /* beta copy for broadcasts */
    vmovsd %xmm0, 32(%rsp)    /* alpha copy for broadcasts */

    mov  %rdi, %r14
    shl  $3, %r14             /* row stride in bytes = 8n */

/* ================= phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ====== */
    mov  %r14, %r8
    imul %rdi, %r8
    add  %rsi, %r8            /* A end */
    mov  %rsi, %r11           /* A cursor (row base) */
    mov  %rdx, %rax           /* u1 cursor */
.Lp1row:
    vmovsd (%rax), %xmm7      /* u1[i] scalar */
    vbroadcastsd (%rax), %ymm15
    add  $8, %rax
    vmovsd (%r10), %xmm8      /* u2[i] scalar */
    vbroadcastsd (%r10), %ymm14
    add  $8, %r10
    mov  8(%rsp), %rdx        /* v1 cursor */
    mov  16(%rsp), %rsi       /* v2 cursor */
    mov  %rdi, %r15
    shr  $2, %r15
    jz  .Lp1tail
.Lp1vec:
    vmovupd (%rdx), %ymm0     /* v1[j..j+3] */
    vmovupd (%rsi), %ymm1     /* v2[j..j+3] */
    vmovupd (%r11), %ymm2     /* A[i][j..j+3] */
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2   /* (A + u1[i]*v1[j]) */
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2   /* + u2[i]*v2[j] */
    vmovupd %ymm2, (%r11)
    add  $32, %rdx
    add  $32, %rsi
    add  $32, %r11
    dec  %r15
    jnz  .Lp1vec
.Lp1tail:
    mov  %rdi, %rcx
    and  $3, %rcx
    jz  .Lp1next
.Lp1sc:
    vmovsd (%rdx), %xmm4      /* v1[j] */
    vmulsd %xmm7, %xmm4, %xmm4
    vmovsd (%rsi), %xmm5      /* v2[j] */
    vmulsd %xmm8, %xmm5, %xmm5
    vmovsd (%r11), %xmm6      /* A[i][j] */
    vaddsd %xmm4, %xmm6, %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%r11)
    add  $8, %rdx
    add  $8, %rsi
    add  $8, %r11
    dec  %rcx
    jnz  .Lp1sc
.Lp1next:
    cmp  %r8, %r11            /* row done? (exactly 8n bytes were advanced) */
    jb   .Lp1row

/* ================= phase 2+3: x[i] += beta*A[j][i]*y[j]; x[i] += z[i] = */
    mov  %rdi, %r9
    and  $-4, %r9             /* n4 */
    vbroadcastsd 24(%rsp), %ymm13   /* beta */
    lea  (%rbp,%r9,8), %r11   /* x bound for vector blocks */
    mov  %rbp, %r10
.Lp2blk:
    cmp  %r11, %r10
    jae  .Lp2tail
    vmovupd (%r10), %ymm0     /* x[ib..ib+3] */
    mov  0(%rsp), %rsi
    add  %r10, %rsi
    sub  %rbp, %rsi           /* A base + ib*8  -> A[0][ib] */
    mov  %rdi, %rcx
    mov  %r12, %rax           /* y cursor */
.Lp2j:
    vbroadcastsd (%rax), %ymm3      /* y[j] */
    vmovupd (%rsi), %ymm2           /* A[j][ib..ib+3] */
    vmulpd  %ymm13, %ymm2, %ymm2    /* beta * A */
    vmulpd  %ymm3, %ymm2, %ymm2     /* * y[j] */
    vaddpd  %ymm2, %ymm0, %ymm0
    add  $8, %rax
    add  %r14, %rsi
    dec  %rcx
    jnz  .Lp2j
    mov  %r10, %rdx
    sub  %rbp, %rdx
    vmovupd (%r13,%rdx), %ymm2      /* z[ib..ib+3] */
    vaddpd  %ymm2, %ymm0, %ymm0     /* + z[i] (after full j sum) */
    vmovupd %ymm0, (%r10)
    add  $32, %r10
    jmp  .Lp2blk
.Lp2tail:
    lea  (%rbp,%rdi,8), %r11  /* x end */
    mov  %r14, %rax
    imul %r9, %rax
    add  0(%rsp), %rax        /* A base + r14*n4 */
    mov  %rax, %rdx           /* per-row A start */
    vmovsd 24(%rsp), %xmm9    /* beta scalar */
.Lp2row:
    cmp  %r11, %r10
    jae  .Lp2done
    vmovsd (%r10), %xmm5      /* x[i] */
    mov  %rdx, %rsi           /* A[i] row base */
    mov  %rdi, %rcx
    mov  %r12, %rax           /* y cursor */
.Lp2tj:
    vmulsd (%rsi), %xmm9, %xmm2     /* beta * A[j][i] */
    vmulsd (%rax), %xmm2, %xmm2     /* * y[j] */
    vaddsd %xmm2, %xmm5, %xmm5
    add  $8, %rax
    add  %r14, %rsi
    dec  %rcx
    jnz  .Lp2tj
    mov  %r10, %r8
    sub  %rbp, %r8
    vaddsd (%r13,%r8), %xmm5, %xmm5  /* x[i] += z[i] */
    vmovsd %xmm5, (%r10)
    add  %r14, %rdx
    add  $8, %r10
    jmp  .Lp2row
.Lp2done:

/* ================= phase 4: w[i] += alpha*A[i][j]*x[j] ================ */
    vbroadcastsd 32(%rsp), %ymm13   /* alpha */
    lea  (%r14,%r14), %r8           /* 2*r14 */
    lea  (%r14,%r14,2), %r9         /* 3*r14 */
    mov  %rdi, %rax
    and  $-4, %rax
    lea  (%rbx,%rax,8), %r11        /* w bound for vector blocks */
    mov  %rbx, %r10
.Lp4blk:
    cmp  %r11, %r10
    jae  .Lp4tail
    vmovupd (%r10), %ymm0           /* w[ib..ib+3] */
    mov  %r10, %rsi
    sub  %rbx, %rsi
    imul %rdi, %rsi                 /* (8*ib)*n = r14*ib bytes */
    add  0(%rsp), %rsi              /* A[ib][0] */
    mov  %rdi, %rcx
    mov  %rbp, %rax                 /* x cursor */
.Lp4j:
    vbroadcastsd (%rax), %ymm12     /* x[j] */
    vmovsd (%rsi), %xmm2            /* A[ib][j]   */
    vmovsd (%rsi,%r14), %xmm3       /* A[ib+1][j] */
    vmovsd (%rsi,%r8), %xmm4        /* A[ib+2][j] */
    vmovsd (%rsi,%r9), %xmm5        /* A[ib+3][j] */
    vunpcklpd %xmm3, %xmm2, %xmm6   /* {A[ib][j], A[ib+1][j]}   */
    vunpcklpd %xmm5, %xmm4, %xmm7   /* {A[ib+2][j], A[ib+3][j]} */
    vinsertf128 $1, %xmm7, %ymm6, %ymm6
    vmulpd  %ymm13, %ymm6, %ymm6    /* alpha * A */
    vmulpd  %ymm12, %ymm6, %ymm6    /* * x[j] */
    vaddpd  %ymm6, %ymm0, %ymm0
    add  $8, %rax
    add  $8, %rsi
    dec  %rcx
    jnz  .Lp4j
    vmovupd %ymm0, (%r10)
    add  $32, %r10
    jmp  .Lp4blk
.Lp4tail:
    lea  (%rbx,%rdi,8), %r11        /* w end */
    vmovsd 32(%rsp), %xmm9          /* alpha scalar */
.Lp4row:
    cmp  %r11, %r10
    jae  .Ldone
    vmovsd (%r10), %xmm5            /* w[i] */
    mov  %r10, %rsi
    sub  %rbx, %rsi
    imul %rdi, %rsi
    add  0(%rsp), %rsi              /* A[i][0] */
    mov  %rdi, %rcx
    mov  %rbp, %rax                 /* x cursor */
.Lp4tj:
    vmulsd (%rsi), %xmm9, %xmm2     /* alpha * A[i][j] */
    vmulsd (%rax), %xmm2, %xmm2     /* * x[j] */
    vaddsd %xmm2, %xmm5, %xmm5
    add  $8, %rax
    add  $8, %rsi
    dec  %rcx
    jnz  .Lp4tj
    vmovsd %xmm5, (%r10)
    add  $8, %r10
    jmp  .Lp4row
.Ldone:
    add  $40, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size gemver, .-gemver
