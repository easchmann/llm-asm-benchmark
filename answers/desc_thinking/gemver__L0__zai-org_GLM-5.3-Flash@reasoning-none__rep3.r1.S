    .section .text
    .globl gemver
    .type gemver, @function
    .p2align 4
gemver:
    /* prologue */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp

    /* scratch: alpha=(%rsp), beta=8(%rsp), saved v1 base=16(%rsp)
       (rsp = entry_rsp - 72; return addr at 72(%rsp)) */
    vmovsd %xmm0, (%rsp)          /* alpha */
    vmovsd %xmm1, 8(%rsp)         /* beta  */

    /* n=%rdi (kept throughout), A=%rbx, u1=%rdx, u2=%r8, v2=%r9 kept;
       stack args: w=80(%rsp), x=88(%rsp), y=96(%rsp), z=104(%rsp) */
    mov  %rsi, %rbx               /* A */
    mov  80(%rsp), %r14           /* w */
    mov  88(%rsp), %r12           /* x */
    mov  96(%rsp), %r13           /* y */
    mov  104(%rsp), %r15          /* z */

/* ===== Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] (bitwise = scalar order) ===== */
    mov  %rcx, 16(%rsp)           /* save v1 base (rcx is reused below) */
    xor  %r10, %r10               /* i = 0 */
.L1_row:
    cmp  %rdi, %r10
    jge  .L1_done
    mov  %r10, %rax
    imul %rdi, %rax               /* i*n */
    lea  (%rbx,%rax,8), %rsi      /* &A[i*n] */
    vbroadcastsd (%rdx,%r10,8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8,%r10,8), %ymm1    /* u2[i] */
    mov  %r9,  %r11               /* v2 cursor (r9 kept as base) */
    mov  16(%rsp), %rax           /* v1 cursor */
    mov  %rdi, %rcx
    shr  $2, %rcx
    test %rcx, %rcx
    je   .L1_tail
.L1_vec:
    vmovupd (%rax), %ymm4
    vmulpd %ymm0, %ymm4, %ymm4    /* u1[i]*v1[j..j+3] */
    vmovupd (%rsi), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5    /* A + u1v1 */
    vmovupd (%r11), %ymm6
    vmulpd %ymm1, %ymm6, %ymm6    /* u2[i]*v2[j..j+3] */
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi)
    add  $32, %rsi
    add  $32, %rax
    add  $32, %r11
    dec  %rcx
    jnz  .L1_vec
.L1_tail:
    mov  %rdi, %rcx
    and  $3, %rcx
    je   .L1_next
.L1_scal:
    vmovsd (%rax), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4    /* u1[i]*v1[j] */
    vmovsd (%rsi), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5    /* A + u1v1 */
    vmovsd (%r11), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4    /* u2[i]*v2[j] */
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi)
    add  $8, %rsi
    add  $8, %rax
    add  $8, %r11
    dec  %rcx
    jnz  .L1_scal
.L1_next:
    inc  %r10
    jmp  .L1_row
.L1_done:

/* ===== Part 2: x[i] += beta * A[j*n+i] * y[j]
   j-outer / i-inner over contiguous rows: every x[i] receives its
   contributions in ascending j order with the same rounding sequence
   as the scalar reference (bitwise identical). ===== */
    vbroadcastsd 8(%rsp), %ymm7   /* beta */
    xor  %r10, %r10               /* j = 0 */
.L2_j:
    cmp  %rdi, %r10
    jge  .L2_done
    mov  %r10, %rax
    imul %rdi, %rax               /* j*n */
    lea  (%rbx,%rax,8), %rsi      /* &A[j*n] */
    vbroadcastsd (%r13,%r10,8), %ymm0   /* y[j] */
    mov  %r12, %rcx               /* x cursor (reset per j) */
    mov  %rdi, %r11
    shr  $2, %r11
    test %r11, %r11
    je   .L2_tail
.L2_vec:
    vmovupd (%rsi), %ymm1         /* A[j][i..i+3] */
    vmulpd %ymm7, %ymm1, %ymm1    /* *beta */
    vmulpd %ymm0, %ymm1, %ymm1    /* *y[j] */
    vmovupd (%rcx), %ymm2         /* x[i..i+3] */
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    add  $32, %rsi
    add  $32, %rcx
    dec  %r11
    jnz  .L2_vec
.L2_tail:
    mov  %rdi, %r9
    and  $3, %r9
    je   .L2_next
.L2_scal:
    vmovsd (%rsi), %xmm3
    vmulsd %xmm7, %xmm3, %xmm3    /* *beta */
    vmulsd %xmm0, %xmm3, %xmm3    /* *y[j] */
    vmovsd (%rcx), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)
    add  $8, %rsi
    add  $8, %rcx
    dec  %r9
    jnz  .L2_scal
.L2_next:
    inc  %r10
    jmp  .L2_j
.L2_done:

/* ===== Part 3: x[i] += z[i] ===== */
    mov  %r12, %rsi               /* x cursor */
    mov  %r15, %rcx               /* z cursor */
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
    mov  %rdi, %r9
    and  $3, %r9
    je   .L3_done
.L3_scal:
    vmovsd (%rsi), %xmm0
    vaddsd (%rcx), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add  $8, %rsi
    add  $8, %rcx
    dec  %r9
    jnz  .L3_scal
.L3_done:

/* ===== Part 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
   Scalar-tail products go into their own accumulator (xmm6): adding
   them into the low lane of the vector accumulator with a VEX.128
   scalar op would zero the upper 128 bits and destroy two vector
   partial lanes. ===== */
    vbroadcastsd (%rsp), %ymm7    /* alpha */
    xor  %r10, %r10               /* i = 0 */
.L4_row:
    cmp  %rdi, %r10
    jge  .L4_done
    mov  %r10, %rax
    imul %rdi, %rax               /* i*n */
    lea  (%rbx,%rax,8), %rsi      /* &A[i*n] */
    mov  %r12, %rcx               /* x cursor */
    vxorpd %ymm2, %ymm2, %ymm2    /* vector accumulator */
    vxorpd %xmm6, %xmm6, %xmm6    /* scalar-tail accumulator */
    mov  %rdi, %r11
    shr  $2, %r11
    test %r11, %r11
    je   .L4_tail
.L4_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rcx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0    /* A*x */
    vaddpd %ymm0, %ymm2, %ymm2
    add  $32, %rsi
    add  $32, %rcx
    dec  %r11
    jnz  .L4_vec
.L4_tail:
    mov  %rdi, %r9
    and  $3, %r9
    je   .L4_hsum
.L4_scal:
    vmovsd (%rsi), %xmm0
    vmulsd (%rcx), %xmm0, %xmm0   /* A*x (separate accumulator) */
    vaddsd %xmm0, %xmm6, %xmm6
    add  $8, %rsi
    add  $8, %rcx
    dec  %r9
    jnz  .L4_scal
.L4_hsum:
    vextractf128 $1, %ymm2, %xmm0 /* [v2, v3] */
    vaddpd  %xmm0, %xmm2, %xmm4   /* [v0+v2, v1+v3] */
    vpermilpd $1, %xmm4, %xmm0    /* [v1+v3, v0+v2] */
    vaddsd  %xmm0, %xmm4, %xmm4   /* vector partial sum */
    vaddsd  %xmm6, %xmm4, %xmm4   /* + scalar-tail products */
    vmulsd  %xmm7, %xmm4, %xmm4   /* * alpha */
    vaddsd  (%r14,%r10,8), %xmm4, %xmm4  /* + w[i] */
    vmovsd  %xmm4, (%r14,%r10,8)
    inc  %r10
    jmp  .L4_row
.L4_done:
    vzeroupper
    add  $32, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
