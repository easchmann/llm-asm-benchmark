/* void gemver(long n, double alpha, double beta, double *A,
               const double *u1, const double *v1, const double *u2,
               const double *v2, double *w, double *x,
               const double *y, const double *z) */

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    /* after 6 pushes: ret addr at [rsp+48]; stack args:
       w=[rsp+56] x=[rsp+64] y=[rsp+72] z=[rsp+80] */

    vmovapd xmm15, xmm0          /* alpha */
    /* beta stays in xmm1 */
    mov  rbp, rdi                /* rbp = n */
    mov  r10, [rsp+56]           /* r10 = w */
    mov  r11, [rsp+64]           /* r11 = x */
    mov  rbx, [rsp+72]           /* rbx = y */
    mov  r12, [rsp+80]           /* r12 = z */
    /* rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2 */
    mov  r15, rbp
    and  r15, -4                 /* r15 = n & -4 (vector boundary) */

/* ---------------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] -------- */
    xor  r14d, r14d              /* i = 0 */
    mov  r13, rsi                /* r13 = current row of A */
.Ls1_row:
    vbroadcastsd ymm2, [rdx + r14*8]     /* u1[i] */
    vbroadcastsd ymm5, [r8  + r14*8]     /* u2[i] */
    xor  eax, eax                /* j = 0 */
.Ls1_vec:
    vmovupd ymm3, [r13 + rax*8]          /* A[i][j..j+3] */
    vmovupd ymm4, [rcx + rax*8]          /* v1[j..j+3] */
    vmulpd  ymm4, ymm4, ymm2
    vaddpd  ymm3, ymm3, ymm4
    vmovupd ymm4, [r9 + rax*8]           /* v2[j..j+3] */
    vmulpd  ymm4, ymm4, ymm5
    vaddpd  ymm3, ymm3, ymm4
    vmovupd [r13 + rax*8], ymm3
    add  rax, 4
    cmp  rax, r15
    jl   .Ls1_vec
.Ls1_tail:
    cmp  rax, rbp
    jge  .Ls1_next
    vmovsd xmm3, [r13 + rax*8]
    vmulsd xmm4, xmm2, [rcx + rax*8]
    vaddsd xmm3, xmm3, xmm4
    vmulsd xmm4, xmm5, [r9 + rax*8]
    vaddsd xmm3, xmm3, xmm4
    vmovsd [r13 + rax*8], xmm3
    inc  rax
    jmp  .Ls1_tail
.Ls1_next:
    lea  r13, [r13 + rbp*8]      /* next row of A */
    inc  r14
    cmp  r14, rbp
    jl   .Ls1_row

/* ---------------- Step 2: x[i] += beta * A[j][i] * y[j] --------------- */
    xor  r14d, r14d              /* r = 0 */
    mov  r13, rsi                /* r13 = current row of A */
.Ls2_row:
    vmulsd xmm2, xmm1, [rbx + r14*8]     /* t = beta * y[r] */
    vbroadcastsd ymm2, xmm2
    xor  eax, eax                /* c = 0 */
.Ls2_vec:
    vmulpd  ymm3, ymm2, [r13 + rax*8]    /* t * A[r][c..c+3] */
    vaddpd  ymm3, ymm3, [r11 + rax*8]    /* + x[c..c+3] */
    vmovupd [r11 + rax*8], ymm3
    add  rax, 4
    cmp  rax, r15
    jl   .Ls2_vec
.Ls2_tail:
    cmp  rax, rbp
    jge  .Ls2_next
    vmulsd xmm3, xmm2, [r13 + rax*8]
    vaddsd xmm3, xmm3, [r11 + rax*8]
    vmovsd [r11 + rax*8], xmm3
    inc  rax
    jmp  .Ls2_tail
.Ls2_next:
    lea  r13, [r13 + rbp*8]
    inc  r14
    cmp  r14, rbp
    jl   .Ls2_row

/* ---------------- Step 3: x[i] += z[i] -------------------------------- */
    xor  eax, eax
.Ls3_vec:
    vmovupd ymm3, [r11 + rax*8]
    vaddpd  ymm3, ymm3, [r12 + rax*8]
    vmovupd [r11 + rax*8], ymm3
    add  rax, 4
    cmp  rax, r15
    jl   .Ls3_vec
.Ls3_tail:
    cmp  rax, rbp
    jge  .Ls3_done
    vmovsd xmm3, [r11 + rax*8]
    vaddsd xmm3, xmm3, [r12 + rax*8]
    vmovsd [r11 + rax*8], xmm3
    inc  rax
    jmp  .Ls3_tail
.Ls3_done:

/* ---------------- Step 4: w[i] += alpha * sum_j A[i][j] * x[j] -------- */
    xor  r14d, r14d              /* i = 0 */
    mov  r13, rsi                /* r13 = current row of A */
.Ls4_row:
    vxorpd ymm3, ymm3, ymm3      /* vector accumulator */
    xor  eax, eax
.Ls4_vec:
    vmovupd ymm4, [r13 + rax*8]          /* A[i][j..j+3] */
    vmulpd  ymm4, ymm4, [r11 + rax*8]    /* * x[j..j+3] */
    vaddpd  ymm3, ymm3, ymm4
    add  rax, 4
    cmp  rax, r15
    jl   .Ls4_vec
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm4, xmm3, xmm3             /* low lane = sum of 4 lanes */
.Ls4_tail:
    cmp  rax, rbp
    jge  .Ls4_store
    vmovsd xmm5, [r13 + rax*8]
    vmulsd xmm5, xmm5, [r11 + rax*8]
    vaddsd xmm4, xmm4, xmm5
    inc  rax
    jmp  .Ls4_tail
.Ls4_store:
    vmulsd xmm4, xmm4, xmm15             /* * alpha */
    vaddsd xmm4, xmm4, [r10]             /* + w[i] */
    vmovsd [r10], xmm4
    add  r10, 8
    lea  r13, [r13 + rbp*8]
    inc  r14
    cmp  r14, rbp
    jl   .Ls4_row

    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    vzeroupper
    ret
    .size gemver, .-gemver
