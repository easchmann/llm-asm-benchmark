.section .text
.globl gemver
.type gemver, @function
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Registers on entry (System V AMD64):
       rdi = n
       rsi = A
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       xmm0 = alpha
       xmm1 = beta
       Stack (after pushes): w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp)
    */

    /* Precompute constants */
    movq    %rdi, %r10            /* r10 = n */
    shlq    $3, %r10              /* r10 = n*8 (byte length of a row) */

    movq    %rdi, %r15            /* r15 = n */
    andq    $-4, %r15             /* r15 = n & -4 */
    shlq    $3, %r15              /* r15 = (n & -4) * 8 (vector loop byte limit) */

    /* ---------- Step 1: A += u1*v1^T + u2*v2^T ---------- */
    xorq    %r14, %r14            /* row index i = 0 */
    movq    %rsi, %r13            /* r13 = current row of A */

.L_step1_outer:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%r14,8), %xmm2      /* u1[i] */
    vmovsd  (%r8,%r14,8), %xmm3       /* u2[i] */
    vbroadcastsd %xmm2, %ymm2         /* ymm2 = u1[i] */
    vbroadcastsd %xmm3, %ymm3         /* ymm3 = u2[i] */

    xorq    %rax, %rax            /* column byte offset = 0 */

.L_step1_vec:
    vmovupd (%r13,%rax), %ymm4        /* A[i][j:j+3] */
    vmovupd (%rcx,%rax), %ymm5        /* v1[j:j+3] */
    vmovupd (%r9,%rax), %ymm6         /* v2[j:j+3] */
    vmulpd  %ymm2, %ymm5, %ymm5       /* u1[i] * v1 */
    vmulpd  %ymm3, %ymm6, %ymm6       /* u2[i] * v2 */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax)        /* store back */
    addq    $32, %rax
    cmpq    %r15, %rax
    jl      .L_step1_vec

.L_step1_tail:
    cmpq    %r10, %rax
    jge     .L_step1_next_row
    vmovsd  (%r13,%rax), %xmm4
    vmovsd  (%rcx,%rax), %xmm5
    vmovsd  (%r9,%rax), %xmm6
    vmulsd  %xmm2, %xmm5, %xmm5       /* xmm2 still holds u1[i] */
    vmulsd  %xmm3, %xmm6, %xmm6       /* xmm3 still holds u2[i] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax)
    addq    $8, %rax
    jmp     .L_step1_tail

.L_step1_next_row:
    incq    %r14
    addq    %r10, %r13            /* advance to next row (r10 = n*8) */
    cmpq    %rdi, %r14
    jl      .L_step1_outer

    /* ---------- Step 2: x += beta * A^T * y ---------- */
    /* Load x and y from stack */
    movq    56(%rsp), %r11            /* x */
    movq    64(%rsp), %rbx            /* y */

    xorq    %r14, %r14            /* row index j = 0 */
    movq    %rsi, %r13            /* r13 = current row of A */

.L_step2_outer:
    vmovsd  (%rbx,%r14,8), %xmm2      /* y[j] */
    vmulsd  %xmm1, %xmm2, %xmm2       /* factor = beta * y[j] */
    vbroadcastsd %xmm2, %ymm2         /* broadcast factor */

    xorq    %rax, %rax            /* column byte offset */

.L_step2_vec:
    vmovupd (%r11,%rax), %ymm3        /* x[i:i+3] */
    vmovupd (%r13,%rax), %ymm4        /* A[j][i:i+3] */
    vmulpd  %ymm2, %ymm4, %ymm4       /* factor * A */
    vaddpd  %ymm4, %ymm3, %ymm3       /* x += ... */
    vmovupd %ymm3, (%r11,%rax)
    addq    $32, %rax
    cmpq    %r15, %rax
    jl      .L_step2_vec

.L_step2_tail:
    cmpq    %r10, %rax
    jge     .L_step2_next_row
    vmovsd  (%r11,%rax), %xmm3
    vmovsd  (%r13,%rax), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4       /* xmm2 low 64 bits = factor */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax)
    addq    $8, %rax
    jmp     .L_step2_tail

.L_step2_next_row:
    incq    %r14
    addq    %r10, %r13
    cmpq    %rdi, %r14
    jl      .L_step2_outer

    /* ---------- Step 3: x += z ---------- */
    movq    72(%rsp), %r12            /* z */

    xorq    %rax, %rax

.L_step3_vec:
    vmovupd (%r11,%rax), %ymm2        /* x */
    vmovupd (%r12,%rax), %ymm3        /* z */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax)
    addq    $32, %rax
    cmpq    %r15, %rax
    jl      .L_step3_vec

.L_step3_tail:
    cmpq    %r10, %rax
    jge     .L_step4_init
    vmovsd  (%r11,%rax), %xmm2
    vaddsd  (%r12,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax)
    addq    $8, %rax
    jmp     .L_step3_tail

    /* ---------- Step 4: w += alpha * A * x ---------- */
.L_step4_init:
    movq    48(%rsp), %r12            /* w */

    xorq    %r14, %r14            /* row index i = 0 */
    movq    %rsi, %r13            /* r13 = current row of A */

.L_step4_outer:
    vxorpd  %ymm5, %ymm5, %ymm5       /* accumulator = 0 */
    xorq    %rax, %rax

.L_step4_vec:
    vmovupd (%r13,%rax), %ymm2        /* A[i][j:j+3] */
    vmovupd (%r11,%rax), %ymm3        /* x[j:j+3] */
    vmulpd  %ymm2, %ymm3, %ymm4       /* A * x */
    vaddpd  %ymm4, %ymm5, %ymm5       /* accumulate */
    addq    $32, %rax
    cmpq    %r15, %rax
    jl      .L_step4_vec

    /* Horizontal sum of ymm5 (4 doubles) -> xmm5[0] */
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm1, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, %xmm6              /* xmm6 = dot product */

.L_step4_tail:
    cmpq    %r10, %rax
    jge     .L_step4_update_w
    vmovsd  (%r13,%rax), %xmm2
    vmovsd  (%r11,%rax), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    addq    $8, %rax
    jmp     .L_step4_tail

.L_step4_update_w:
    vmulsd  %xmm0, %xmm6, %xmm6       /* alpha * dot */
    /* Load w[i] using computed address to avoid SIB with two high registers */
    leaq    (%r12,%r14,8), %rax
    vmovsd  (%rax), %xmm7             /* w[i] */
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rax)             /* store w[i] */

    incq    %r14
    addq    %r10, %r13
    cmpq    %rdi, %r14
    jl      .L_step4_outer

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size gemver, .-gemver
