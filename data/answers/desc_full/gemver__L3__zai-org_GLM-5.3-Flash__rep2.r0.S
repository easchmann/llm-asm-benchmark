/* gemver: x86-64 GNU assembly (AT&T syntax), System V ABI.
   Uses AVX2 + FMA3 (no AVX-512), no external calls. */

    .text
    .globl gemver
    .p2align 4
gemver:
    /* Save callee-saved registers (5 pushes -> stack args at rsp+48..) */
    push rbx
    push rbp
    push r12
    push r13
    push r14

    /* Register assignment:
       rbx = n
       r12 = A
       rdx = u1 (as passed)
       rbp = v1 (as passed in rcx)
       r8  = u2 (as passed)
       r9  = v2 (as passed)
       r14 = x      (loaded from stack)
       rbp = y      (re-used in phase 2)
       r13 = w      (loaded from stack)
       xmm15 = beta (then alpha scalar in phase 3)
       ymm13 = alpha broadcast
       r11 = n & ~3 (vectorized length, blocks of 4 doubles)
       Stack args after 5 pushes + return address (offset +8):
         w = [rsp+48], x = [rsp+56], y = [rsp+64], z = [rsp+72] */

    mov     rbx, rdi               /* n */
    mov     r12, rsi               /* A */
    mov     rbp, rcx               /* v1 */
    vmovapd xmm15, xmm1            /* beta */
    vbroadcastsd ymm13, xmm0       /* alpha (low lane = alpha as well) */
    mov     r11, rbx
    and     r11, -4                /* n4 = n & ~3 */

/* ---------------- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] -------- */
    xor     esi, esi               /* i = 0 */
.Lp1_i:
    /* row pointer = A + i*n*8 */
    mov     rax, rsi
    imul    rax, rbx
    shl     rax, 3
    lea     r10, [r12 + rax]
    /* broadcast u1[i] and u2[i] */
    vmovsd  xmm2, [rdx + rsi*8]
    vbroadcastsd ymm2, xmm2         /* u1[i] in all lanes */
    vmovsd  xmm3, [r8 + rsi*8]
    vbroadcastsd ymm3, xmm3         /* u2[i] in all lanes */

    xor     eax, eax               /* j = 0 */
.Lp1_vec:
    cmp     rax, r11
    jae     .Lp1_tail
    vmovupd ymm0, [r10 + rax*8]     /* A[i][j..j+3] */
    vfmadd231pd ymm0, ymm2, [rbp + rax*8]   /* += u1[i]*v1[j..] */
    vfmadd231pd ymm0, ymm3, [r9 + rax*8]    /* += u2[i]*v2[j..] */
    vmovupd [r10 + rax*8], ymm0
    add     rax, 4
    jmp     .Lp1_vec
.Lp1_tail:
    cmp     rax, rbx
    jae     .Lp1_next
.Lp1_tloop:
    vmovsd  xmm0, [r10 + rax*8]
    vmulsd  xmm1, xmm2, [rbp + rax*8]
    vmulsd  xmm4, xmm3, [r9 + rax*8]
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm4
    vmovsd  [r10 + rax*8], xmm0
    inc     rax
    cmp     rax, rbx
    jb      .Lp1_tloop
.Lp1_next:
    inc     rsi
    cmp     rsi, rbx
    jb      .Lp1_i

/* ---------------- Phase 2: x[i] += beta * (A^T y)[i];  x[i] += z[i] ----
   Row-wise accumulation: for each j, x[i] += (beta*y[j]) * A[j][i].     */
    mov     r14, [rsp + 56]        /* x */
    mov     rbp, [rsp + 64]        /* y */
    xor     esi, esi               /* j = 0 */
.Lp2_j:
    vmulsd  xmm0, xmm15, [rbp + rsi*8]      /* t = beta * y[j] */
    vbroadcastsd ymm0, xmm0
    /* row pointer = A + j*n*8 */
    mov     rax, rsi
    imul    rax, rbx
    shl     rax, 3
    lea     r10, [r12 + rax]

    xor     eax, eax               /* i = 0 */
.Lp2_vec:
    cmp     rax, r11
    jae     .Lp2_tail
    vmovupd ymm1, [r14 + rax*8]     /* x[i..i+3] */
    vfmadd231pd ymm1, ymm0, [r10 + rax*8]   /* += t * A[j][i..] */
    vmovupd [r14 + rax*8], ymm1
    add     rax, 4
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     rax, rbx
    jae     .Lp2_next
.Lp2_tloop:
    vmovsd  xmm1, [r14 + rax*8]
    vfmadd231sd xmm1, xmm0, [r10 + rax*8]
    vmovsd  [r14 + rax*8], xmm1
    inc     rax
    cmp     rax, rbx
    jb      .Lp2_tloop
.Lp2_next:
    inc     rsi
    cmp     rsi, rbx
    jb      .Lp2_j

    /* x[i] += z[i] */
    mov     rcx, [rsp + 72]        /* z */
    xor     eax, eax
.Lz_vec:
    cmp     rax, r11
    jae     .Lz_tail
    vmovupd ymm0, [r14 + rax*8]
    vaddpd  ymm0, ymm0, [rcx + rax*8]
    vmovupd [r14 + rax*8], ymm0
    add     rax, 4
    jmp     .Lz_vec
.Lz_tail:
    cmp     rax, rbx
    jae     .Lp3_start
.Lz_tloop:
    vmovsd  xmm0, [r14 + rax*8]
    vaddsd  xmm0, xmm0, [rcx + rax*8]
    vmovsd  [r14 + rax*8], xmm0
    inc     rax
    cmp     rax, rbx
    jb      .Lz_tloop

/* ---------------- Phase 3: w[i] += alpha * sum_j A[i][j] * x[j] ------- */
.Lp3_start:
    mov     r13, [rsp + 48]        /* w */
    vmovapd xmm15, xmm13           /* scalar alpha (low lane), keep ymm13 intact */
    xor     esi, esi               /* i = 0 */
.Lp3_i:
    /* row pointer = A + i*n*8 */
    mov     rax, rsi
    imul    rax, rbx
    shl     rax, 3
    lea     r10, [r12 + rax]

    vxorpd  ymm1, ymm1, ymm1       /* vector accumulator */
    vxorpd  xmm2, xmm2, xmm2       /* scalar accumulator (tail) */
    xor     eax, eax               /* j = 0 */
.Lp3_vec:
    cmp     rax, r11
    jae     .Lp3_tail
    vmulpd  ymm0, ymm13, [r10 + rax*8]      /* alpha * A[i][j..j+3] */
    vfmadd231pd ymm1, ymm0, [r14 + rax*8]   /* acc += ... * x[j..j+3] */
    add     rax, 4
    jmp     .Lp3_vec
.Lp3_tail:
    cmp     rax, rbx
    jae     .Lp3_red
.Lp3_tloop:
    vmulsd  xmm0, xmm15, [r10 + rax*8]      /* alpha * A[i][j] */
    vfmadd231sd xmm2, xmm0, [r14 + rax*8]   /* sacc += ... * x[j] */
    inc     rax
    cmp     rax, rbx
    jb      .Lp3_tloop
.Lp3_red:
    /* horizontal sum of ymm1 into xmm0 low lane */
    vextractf128 xmm0, ymm1, 1
    vaddpd  xmm0, xmm0, xmm1        /* {a0+a2, a1+a3} */
    vmovhlps xmm4, xmm4, xmm0       /* xmm4 low = a1+a3 */
    vaddsd  xmm0, xmm0, xmm4        /* full sum */
    /* w[i] += sum + scalar tail + initial w[i] */
    vaddsd  xmm2, xmm2, xmm0
    vaddsd  xmm2, xmm2, [r13 + rsi*8]
    vmovsd  [r13 + rsi*8], xmm2
    inc     rsi
    cmp     rsi, rbx
    jb      .Lp3_i

    vzeroupper
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
