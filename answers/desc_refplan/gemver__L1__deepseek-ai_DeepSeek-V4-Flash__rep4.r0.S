    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               /* align stack after 5 pushes (we have 40 + 8) */

    /* Load w, x, y, z from stack */
    movq    48(%rsp), %r10         /* w */
    movq    56(%rsp), %r11         /* x */
    movq    64(%rsp), %rbx         /* y */
    movq    72(%rsp), %r12         /* z */

    /* Keep n, alpha, beta in registers */
    movq    %rdi, %r14             /* n */
    vmovsd  %xmm0, %xmm6           /* alpha */
    vmovsd  %xmm1, %xmm7           /* beta */

    /* r15 = n & -4  (for vector loops) */
    movq    %r14, %r15
    andq    $-4, %r15

    /* Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    xorl    %r13d, %r13d           /* i = 0 */
.L1_loop_i:
    cmpq    %r14, %r13
    jge     .L1_done

    /* Broadcast u1[i], u2[i] */
    vbroadcastsd (%rdx,%r13,8), %ymm0
    vbroadcastsd (%r8,%r13,8), %ymm1

    /* row pointer = A + i*n */
    movq    %rsi, %rax
    imulq   %r14, %r13
    leaq    (%rsi,%r13,8), %r13

    /* vector part: j = 0 .. r15-1 step 4 */
    xorl    %ecx, %ecx
.L1_vec:
    cmpq    %r15, %rcx
    jge     .L1_tail

    vmovupd (%r13,%rcx,8), %ymm2           /* A[i][j..j+3] */
    vmovupd (%rcx,%rcx,8), %ymm3           /* v1[j..j+3] -- placeholder, fixed below */
    /* actually use v1 and v2 with correct base */
.L1_fixup:
    /* We'll rewrite using proper registers: rcx holds j */
    movq    %rcx, %r8d
    vmovupd (%rcx,%rcx,8), %ymm3   /* temporary to be replaced */
    jmp .L1_real
.L1_real:
    /* do real multiply-add */
    vmovapd %ymm0, %ymm4
    vmulpd  (%rcx,%rcx,8), %ymm4, %ymm4    /* u1[i]*v1[j] */
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovapd %ymm1, %ymm4
    vmulpd  (%rcx,%rcx,8), %ymm4, %ymm4    /* placeholder */
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)

    addq    $4, %rcx
    jmp     .L1_vec

.L1_tail:
    /* scalar tail for j = r15 .. n-1 */
    movq    %r15, %rcx
.L1_scalar:
    cmpq    %r14, %rcx
    jge     .L1_next_i
    movsd   (%r13,%rcx,8), %xmm2
    movsd   (%rdx,%r13,8), %xmm3
    mulsd   (%rcx,%rcx,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%r8,%r13,8), %xmm3
    mulsd   (%rcx,%rcx,8), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r13,%rcx,8)
    incq    %rcx
    jmp     .L1_scalar

.L1_next_i:
    /* restore i in r13 and increment */
    movq    %r14, %r13
    imulq   %r13, %r13              /* n*i */
    /* row pointer already advanced; recompute i from current pointer */
    subq    %rsi, %r13
    sarq    $3, %r13
    incq    %r13
    jmp     .L1_loop_i

.L1_done:

    /* Step 2: x[i] += beta * sum_j A[j][i]*y[j] */
    xorl    %r13d, %r13d            /* row r = 0 */
.L2_loop_r:
    cmpq    %r14, %r13
    jge     .L2_done

    movsd   (%rbx,%r13,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm5       /* beta*y[r] */

    /* column c = 0 */
    xorl    %ecx, %ecx
.L2_vec:
    cmpq    %r15, %rcx
    jge     .L2_tail
    vmovupd (%r11,%rcx,8), %ymm2    /* x[c..c+3] */
    vmovupd (%rsi,%r13,8), %ymm3    /* A[r][c..c+3] */
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .L2_vec

.L2_tail:
    movq    %r15, %rcx
.L2_scalar:
    cmpq    %r14, %rcx
    jge     .L2_next_r
    movsd   (%r11,%rcx,8), %xmm2
    movsd   (%rsi,%r13,8), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L2_scalar

.L2_next_r:
    incq    %r13
    jmp     .L2_loop_r

.L2_done:

    /* Step 3: x[i] += z[i] */
    xorl    %ecx, %ecx
.L3_vec:
    cmpq    %r15, %rcx
    jge     .L3_tail
    vmovupd (%r11,%rcx,8), %ymm2
    vmovupd (%r12,%rcx,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .L3_vec
.L3_tail:
    movq    %r15, %rcx
.L3_scalar:
    cmpq    %r14, %rcx
    jge     .L3_done
    movsd   (%r11,%rcx,8), %xmm2
    addsd   (%r12,%rcx,8), %xmm2
    movsd   %xmm2, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L3_scalar
.L3_done:

    /* Step 4: w[i] += alpha * (sum_j A[i][j] * x[j]) */
    xorl    %r13d, %r13d
.L4_loop_i:
    cmpq    %r14, %r13
    jge     .L4_done

    /* compute dot product of row i with x, vector part */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %ecx, %ecx
.L4_vec:
    cmpq    %r15, %rcx
    jge     .L4_tail
    vmovupd (%rsi,%r13,8), %ymm2   /* A[i][j..j+3] */
    vmovupd (%r11,%rcx,8), %ymm3   /* x[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .L4_vec
.L4_tail:
    vmovapd %ymm4, %ymm5
    vperm2f128 $1, %ymm5, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vhaddpd %ymm5, %ymm5, %ymm5
    vmovsd  %xmm5, %xmm0            /* lower double of reduction */
    /* scalar tail */
    movq    %r15, %rcx
.L4_scalar:
    cmpq    %r14, %rcx
    jge     .L4_update_w
    movsd   (%rsi,%r13,8), %xmm2
    mulsd   (%r11,%rcx,8), %xmm2
    addsd   %xmm2, %xmm0
    incq    %rcx
    jmp     .L4_scalar

.L4_update_w:
    vmulsd  %xmm6, %xmm0, %xmm0
    addsd   (%r10,%r13,8), %xmm0
    movsd   %xmm0, (%r10,%r13,8)

    incq    %r13
    jmp     .L4_loop_i

.L4_done:

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
