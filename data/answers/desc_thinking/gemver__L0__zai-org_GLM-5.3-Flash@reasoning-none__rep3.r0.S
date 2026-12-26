    .section .text
    .globl gemver
    .type gemver, @function
    .p2align 4
gemver:
    /* prologue */
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp

    /* stash scalar constants */
    vmovsd %xmm0, (%rsp)          /* alpha */
    vmovsd %xmm1, 8(%rsp)         /* beta  */

    /* base pointers: n=rdi, A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9,
       w=rbp+16, x=rbp+24, y=rbp+32, z=rbp+40 */
    mov  %rsi, %rbx               /* A */
    mov  24(%rbp), %r12           /* x */
    mov  32(%rbp), %r13           /* y */
    mov  %rcx, %r14               /* v1 */
    mov  %r9,  %r15               /* v2 */

/* ===== Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ===== */
    xor  %r10, %r10               /* i = 0 */
.L1_row:
    cmp  %rdi, %r10
    jge  .L1_done
    mov  %r10, %rax
    imul %rdi, %rax
    lea  (%rbx,%rax,8), %rax      /* running cursor = &A[i*n] */
    vbroadcastsd (%rdx,%r10,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%r10,8),  %ymm1   /* u2[i] */
    mov  %r14, %rcx               /* v1 cursor */
    mov  %r15, %r9                /* v2 cursor */
    mov  %rdi, %r11
    shr  $2, %r11
    test %r11, %r11
    je   .L1_tail
.L1_vec:
    vmovupd (%rcx), %ymm4
    vmulpd %ymm0, %ymm4, %ymm4    /* u1[i]*v1[j..] */
    vmovupd (%rax), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5    /* A + u1[i]*v1 */
    vmovupd (%r9), %ymm6
    vmulpd %ymm1, %ymm6, %ymm6    /* u2[i]*v2[j..] */
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rax)
    add  $32, %rax
    add  $32, %rcx
    add  $32, %r9
    dec  %r11
    jnz  .L1_vec
.L1_tail:
    mov  %rdi, %rsi
    and  $3, %rsi
    je   .L1_next
.L1_scal:
    vmovsd (%rcx), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vaddsd (%rax), %xmm4, %xmm4
    vmovsd (%r9), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rax)
    add  $8, %rax
    add  $8, %rcx
    add  $8, %r9
    dec  %rsi
    jnz  .L1_scal
.L1_next:
    inc  %r10
    jmp  .L1_row
.L1_done:

/* ===== Part 2: x[i] += beta * sum_j A[j*n+i]*y[j] =====
   Blocked over 4 consecutive i's; for a fixed block the inner
   loop sweeps j in order, so per-element accumulation order
   matches the scalar reference exactly. */
    vbroadcastsd 8(%rsp), %ymm7   /* beta */
    mov  %rdi, %r9
    shr  $2, %r9                  /* number of full 4-column blocks */
    test %r9, %r9
    je   .L2_colrest
    mov  %r12, %rsi               /* x block cursor */
    xor  %r10, %r10               /* byte offset of column block */
.L2_blk:
    lea  (%rbx,%r10), %rdx        /* row cursor (adds n*doubles per j) */
    vmovupd (%rsi), %ymm5         /* acc = x[i..i+3] */
    mov  %r13, %rax               /* y cursor */
    mov  %rdi, %r11               /* j = n */
.L2_j:
    vbroadcastsd (%rax), %ymm6    /* y[j] */
    vmovupd (%rdx), %ymm0         /* A[j][i..i+3] */
    vmulpd %ymm7, %ymm0, %ymm0    /* beta*A */
    vmulpd %ymm6, %ymm0, %ymm0    /* *y[j] */
    vaddpd %ymm0, %ymm5, %ymm5
    lea  (%rdx,%rdi,8), %rdx      /* next row */
    add  $8, %rax
    dec  %r11
    jnz  .L2_j
    vmovupd %ymm5, (%rsi)
    add  $32, %rsi
    add  $32, %r10
    dec  %r9
    jnz  .L2_blk
.L2_colrest:
    mov  %rdi, %r8
    and  $3, %r8                  /* trailing columns */
    je   .L2_done
    mov  %rdi, %rcx
    and  $-4, %rcx                /* first trailing column index */
.L2_col:
    vmovsd (%r12,%rcx,8), %xmm5   /* acc = x[i] */
    mov  %rbx, %rdx
    lea  (%rdx,%rcx,8), %rdx      /* &A[0*n + i] */
    mov  %r13, %rax
    mov  %rdi, %r11
.L2_colj:
    vmovsd (%rdx), %xmm0          /* A[j*n+i] */
    vmulsd %xmm7, %xmm0, %xmm0    /* beta*A */
    vmulsd (%rax), %xmm0, %xmm0   /* *y[j] */
    vaddsd %xmm0, %xmm5, %xmm5
    lea  (%rdx,%rdi,8), %rdx
    add  $8, %rax
    dec  %r11
    jnz  .L2_colj
    vmovsd %xmm5, (%r12,%rcx,8)
    inc  %rcx
    dec  %r8
    jnz  .L2_col
.L2_done:

/* ===== Part 3: x[i] += z[i] ===== */
    mov  %r12, %rsi
    mov  40(%rbp), %rcx           /* z */
    mov  %rdi, %r11
    shr  $2, %r11
    test %r11, %r11
    je   .L3_tail
.L3_vec:
    vmovupd (%rsi), %ymm0
    vaddpd (%rcx), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add  $32, %rsi
    add  $32, %rcx
    dec  %r11
    jnz  .L3_vec
.L3_tail:
    mov  %rdi, %r11
    and  $3, %r11
    je   .L3_done
.L3_scal:
    vmovsd (%rsi), %xmm0
    vaddsd (%rcx), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add  $8, %rsi
    add  $8, %rcx
    dec  %r11
    jnz  .L3_scal
.L3_done:

/* ===== Part 4: w[i] += alpha * sum_j A[i*n+j]*x[j] ===== */
    vbroadcastsd (%rsp), %ymm7    /* alpha */
    mov  16(%rbp), %r15           /* w */
    xor  %r10, %r10               /* i = 0 */
.L4_row:
    cmp  %rdi, %r10
    jge  .L4_done
    mov  %r10, %rax
    imul %rdi, %rax
    lea  (%rbx,%rax,8), %rsi      /* running cursor = &A[i*n] */
    mov  %r12, %rdx               /* x cursor */
    vxorpd %ymm2, %ymm2, %ymm2    /* accA = 0 */
    vxorpd %ymm3, %ymm3, %ymm3    /* accB = 0 */
    mov  %rdi, %rax
    shr  $3, %rax
    test %rax, %rax
    je   .L4_rem4
.L4_vec8:                         /* 8 doubles (2 vectors) per iteration */
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd 32(%rsi), %ymm0
    vmovupd 32(%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm3, %ymm3
    add  $64, %rsi
    add  $64, %rdx
    dec  %rax
    jnz  .L4_vec8
.L4_rem4:
    mov  %rdi, %rax
    and  $7, %rax
    shr  $2, %rax
    test %rax, %rax
    je   .L4_tail
.L4_vec4:                         /* one more 4-vector */
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    add  $32, %rsi
    add  $32, %rdx
.L4_tail:
    mov  %rdi, %rax
    and  $3, %rax
    je   .L4_hsum
.L4_scal:                         /* up to 3 remaining elements, sequential */
    vmovsd (%rsi), %xmm0
    vmulsd (%rdx), %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    add  $8, %rsi
    add  $8, %rdx
    dec  %rax
    jnz  .L4_scal
.L4_hsum:                         /* horizontal sum of the two accumulators */
    vaddpd %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm7, %xmm2, %xmm2    /* * alpha */
    vaddsd (%r15,%r10,8), %xmm2, %xmm2   /* + w[i] */
    vmovsd %xmm2, (%r15,%r10,8)
    inc  %r10
    jmp  .L4_row
.L4_done:
    vzeroupper
    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size gemver, .-gemver
