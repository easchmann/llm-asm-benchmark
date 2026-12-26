    .text
    .globl gemver
    .type  gemver, @function
gemver:
    /* Save callee-saved registers */
    push rbx
    push r12
    push r13
    push r14
    push r15

    /* Stack arguments (after 8 pushes of our own + 5 saved regs = was 8/16/24/32 on entry) */
    mov  r10, [rsp + 48]        /* w */
    mov  r11, [rsp + 56]        /* x */
    mov  rbx, [rsp + 64]        /* y */
    mov  r12, [rsp + 72]        /* z */

    /* r15 = number of columns handled by vector loop = n & -4 */
    mov  r15, rdi
    and  r15, -4

    /* beta in every lane of ymm6 */
    vbroadcastsd ymm6, xmm1

/* ========== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ========== */
    mov  r13, rsi               /* r13 -> current row of A */
    xor  r14d, r14d             /* r14 = i */
.L1_row:
    vbroadcastsd ymm2, [rdx + r14*8]   /* u1[i] */
    vbroadcastsd ymm3, [r8  + r14*8]   /* u2[i] */
    xor  eax, eax               /* rax = j */
.L1_vec:
    vmovupd ymm4, [r13 + rax*8]
    vmulpd  ymm5, ymm2, [rcx + rax*8]
    vaddpd  ymm4, ymm4, ymm5
    vmulpd  ymm5, ymm3, [r9  + rax*8]
    vaddpd  ymm4, ymm4, ymm5
    vmovupd [r13 + rax*8], ymm4
    add  rax, 4
    cmp  rax, r15
    jl   .L1_vec
.L1_tail:
    cmp  rax, rdi
    jge  .L1_next
    vmovsd xmm4, [r13 + rax*8]
    vmulsd xmm5, xmm2, [rcx + rax*8]
    vaddsd xmm4, xmm4, xmm5
    vmulsd xmm5, xmm3, [r9  + rax*8]
    vaddsd xmm4, xmm4, xmm5
    vmovsd [r13 + rax*8], xmm4
    inc  rax
    jmp  .L1_tail
.L1_next:
    inc  r14
    lea  r13, [r13 + rdi*8]     /* advance to next row of A */
    cmp  r14, rdi
    jl   .L1_row

/* ========== Step 2: x[i] += beta * sum_j A[j][i] * y[j] ========== */
    mov  r13, rsi               /* r13 -> current row of A */
    xor  r14d, r14d             /* r14 = row index r */
.L2_row:
    vbroadcastsd ymm2, [rbx + r14*8]   /* y[r] */
    vmulpd  ymm2, ymm2, ymm6           /* t = beta * y[r] */
    xor  eax, eax               /* rax = column c */
.L2_vec:
    vmovupd ymm4, [r11 + rax*8]
    vmulpd  ymm5, ymm2, [r13 + rax*8]
    vaddpd  ymm4, ymm4, ymm5
    vmovupd [r11 + rax*8], ymm4
    add  rax, 4
    cmp  rax, r15
    jl   .L2_vec
.L2_tail:
    cmp  rax, rdi
    jge  .L2_next
    vmovsd xmm4, [r11 + rax*8]
    vmulsd xmm5, xmm2, [r13 + rax*8]
    vaddsd xmm4, xmm4, xmm5
    vmovsd [r11 + rax*8], xmm4
    inc  rax
    jmp  .L2_tail
.L2_next:
    inc  r14
    lea  r13, [r13 + rdi*8]
    cmp  r14, rdi
    jl   .L2_row

/* ========== Step 3: x[i] += z[i] ========== */
    xor  eax, eax
.L3_vec:
    vmovupd ymm4, [r11 + rax*8]
    vaddpd  ymm4, ymm4, [r12 + rax*8]
    vmovupd [r11 + rax*8], ymm4
    add  rax, 4
    cmp  rax, r15
    jl   .L3_vec
.L3_tail:
    cmp  rax, rdi
    jge  .L3_done
    vmovsd  xmm4, [r11 + rax*8]
    vaddsd  xmm4, xmm4, [r12 + rax*8]
    vmovsd [r11 + rax*8], xmm4
    inc  rax
    jmp  .L3_tail
.L3_done:

/* ========== Step 4: w[i] += alpha * sum_j A[i][j] * x[j] ========== */
    mov  r13, rsi               /* r13 -> current row of A */
    xor  r14d, r14d             /* r14 = i */
.L4_row:
    vxorpd ymm2, ymm2, ymm2     /* dot product accumulator (4 lanes) */
    xor  eax, eax               /* rax = j */
.L4_vec:
    vmovupd ymm4, [r13 + rax*8]
    vmulpd  ymm4, ymm4, [r11 + rax*8]
    vaddpd  ymm2, ymm2, ymm4
    add  rax, 4
    cmp  rax, r15
    jl   .L4_vec
    /* combine lanes: {l0+h0, l1+h1} */
    vextractf128 xmm3, ymm2, 1
    vaddpd  xmm2, xmm2, xmm3
.L4_tail:
    cmp  rax, rdi
    jge  .L4_reduce
    vmovsd  xmm4, [r13 + rax*8]
    vmulsd  xmm4, xmm4, [r11 + rax*8]
    vaddsd  xmm2, xmm2, xmm4    /* scalar adds folded into lane 0 */
    inc  rax
    jmp  .L4_tail
.L4_reduce:
    vpermilpd xmm3, xmm2, 1
    vaddsd   xmm2, xmm2, xmm3   /* full dot product in xmm2 */
    vmulsd   xmm2, xmm2, xmm0   /* * alpha */
    vaddsd   xmm2, xmm2, [r10 + r14*8]
    vmovsd   [r10 + r14*8], xmm2
    inc  r14
    lea  r13, [r13 + rdi*8]
    cmp  r14, rdi
    jl   .L4_row

    /* Restore and return */
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    vzeroupper
    ret
    .size gemver, .-gemver
