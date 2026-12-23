    .text
    .globl gemver
    .type  gemver, @function
gemver:
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Stack args: after 5 pushes, w,x,y,z are at 48,56,64,72(%rsp) */
    mov  48(%rsp), %r10        /* w  */
    mov  56(%rsp), %r11        /* x  */
    mov  64(%rsp), %rbx        /* y  */
    mov  72(%rsp), %r12        /* z  */

    /* r15 = number of columns handled by vector loop = n & -4 */
    mov  %rdi, %r15
    and  $-4, %r15

    /* beta broadcast into ymm6 */
    vbroadcastsd %xmm1, %ymm6

/* ========== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ========== */
    mov  %rsi, %r13            /* r13 -> current row of A */
    xor  %r14d, %r14d          /* r14 = i */
.L1_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r14,8),  %ymm3   /* u2[i] */
    xor  %eax, %eax            /* rax = j */
.L1_vec:
    cmp  %r15, %rax            /* top-tested: skip if rax >= r15 */
    jge  .L1_tail
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  (%r9,%rax,8),  %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add  $4, %rax
    jmp  .L1_vec
.L1_tail:
    cmp  %rdi, %rax
    jge  .L1_next
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%rcx,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmulsd (%r9,%rax,8),  %xmm3, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    inc  %rax
    jmp  .L1_tail
.L1_next:
    inc  %r14
    lea  (%r13,%rdi,8), %r13   /* advance to next row of A */
    cmp  %rdi, %r14
    jl   .L1_row

/* ========== Step 2: x[i] += beta * sum_j A[j][i] * y[j] ========== */
    mov  %rsi, %r13            /* r13 -> current row of A */
    xor  %r14d, %r14d          /* r14 = row index r */
.L2_row:
    vbroadcastsd (%rbx,%r14,8), %ymm2   /* y[r] */
    vmulpd  %ymm6, %ymm2, %ymm2         /* t = beta * y[r] */
    xor  %eax, %eax            /* rax = column c */
.L2_vec:
    cmp  %r15, %rax
    jge  .L2_tail
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%r13,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    add  $4, %rax
    jmp  .L2_vec
.L2_tail:
    cmp  %rdi, %rax
    jge  .L2_next
    vmovsd (%r11,%rax,8), %xmm4
    vmulsd (%r13,%rax,8), %xmm2, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r11,%rax,8)
    inc  %rax
    jmp  .L2_tail
.L2_next:
    inc  %r14
    lea  (%r13,%rdi,8), %r13
    cmp  %rdi, %r14
    jl   .L2_row

/* ========== Step 3: x[i] += z[i] ========== */
    xor  %eax, %eax
.L3_vec:
    cmp  %r15, %rax
    jge  .L3_tail
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    add  $4, %rax
    jmp  .L3_vec
.L3_tail:
    cmp  %rdi, %rax
    jge  .L3_done
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    inc  %rax
    jmp  .L3_tail
.L3_done:

/* ========== Step 4: w[i] += alpha * sum_j A[i][j] * x[j] ========== */
    mov  %rsi, %r13            /* r13 -> current row of A */
    xor  %r14d, %r14d          /* r14 = i */
.L4_row:
    vxorpd %ymm2, %ymm2, %ymm2 /* dot product accumulator (4 lanes) */
    xor  %eax, %eax            /* rax = j */
.L4_vec:
    cmp  %r15, %rax
    jge  .L4_comb
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%r11,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add  $4, %rax
    jmp  .L4_vec
.L4_comb:
    /* combine the two 128-bit halves */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
.L4_tail:
    cmp  %rdi, %rax
    jge  .L4_reduce
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r11,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2  /* scalar terms folded into lane 0 */
    inc  %rax
    jmp  .L4_tail
.L4_reduce:
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2  /* full dot product in xmm2 */
    vmulsd  %xmm0, %xmm2, %xmm2  /* * alpha */
    vaddsd  (%r10,%r14,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r14,8)
    inc  %r14
    lea  (%r13,%rdi,8), %r13
    cmp  %rdi, %r14
    jl   .L4_row

    /* Restore and return */
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size gemver, .-gemver
