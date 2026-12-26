/* gemver.S — Corrected implementation */
.text
.globl gemver
.type gemver, @function

gemver:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save n in r12 (callee-saved) */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = A */
    movq    %rdx, %r14          /* r14 = u1 */
    movq    %rcx, %r15          /* r15 = v1 */
    /* r8  = u2, r9 = v2 (caller-saved, but we have them) */
    /* We'll store u2 and v2 in callee-saved regs too */
    movq    %r8,  %rbx          /* rbx = u2 */
    movq    %r9,  %rsi          /* rsi = v2 (will save v2 by pushing) */

    /* Store alpha (xmm0) and beta (xmm1) in xmm12, xmm13 */
    vmovsd  %xmm0, %xmm12
    vmovsd  %xmm1, %xmm13

    /* Load w, x, y, z from stack */
    movq    16(%rbp), %r8       /* r8 = w */
    movq    24(%rbp), %r9       /* r9 = x */
    movq    32(%rbp), %r10      /* r10 = y */
    movq    40(%rbp), %r11      /* r11 = z */
    /* Save these in callee-saved regs */
    pushq   %r8                 /* saved w */
    pushq   %r9                 /* saved x */
    pushq   %r10                /* saved y */
    pushq   %r11                /* saved z */
    /* Now pop order gives: z, y, x, w */
    /* We'll pop them back later accordingly */

    /* Keep u2 in rbx, v2 in rsi (caller-saved, but we won't call functions) */

    /* ---------- Step 1: A += u1*v1^T + u2*v2^T ---------- */
    xorl    %r8d, %r8d          /* i = 0 */
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_done

    /* compute row base */
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi /* rdi = &A[i][0] */

    /* load u1[i], u2[i] */
    vmovsd  (%r14,%r8,8), %xmm0
    vmovsd  (%rbx,%r8,8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    xorl    %r9d, %r9d          /* j = 0 */
.L1_j:
    cmpq    %r12, %r9
    jge     .L1_next_i

    /* load v1[j], v2[j] */
    vmovsd  (%r15,%r9,8), %xmm2
    vmovsd  (%rsi,%r9,8),  %xmm3

    /* A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] */
    vmovsd  (%rdi,%r9,8), %xmm4
    vfmadd231sd %xmm2, %xmm0, %xmm4
    vfmadd231sd %xmm3, %xmm1, %xmm4
    vmovsd  %xmm4, (%rdi,%r9,8)

    incq    %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r8
    jmp     .L1_i
.L1_done:

    /* ---------- Step 2: x = beta * A^T * y + z ---------- */
    /* Pop saved pointers: z, y, x, w */
    popq    %r11               /* r11 = z */
    popq    %r10               /* r10 = y */
    popq    %r9                /* r9  = x */
    popq    %r8                /* r8  = w */

    xorl    %r14d, %r14d       /* i = 0 */  (reuse r14, but r14 holds u1; we'll save it)
    /* We need u1 for nothing further, so we can reuse r14 as i. But we still need v2? No, after step 1 done. We can reuse all caller-saved regs. */
    /* Use r14 as i, r15 as j, rbx as temp */
    xorl    %r14d, %r14d
.L2_i:
    cmpq    %r12, %r14
    jge     .L2_done

    vxorpd  %xmm0, %xmm0, %xmm0   /* sum = 0 */
    xorl    %r15d, %r15d          /* j = 0 */
.L2_j:
    cmpq    %r12, %r15
    jge     .L2_sum_done

    /* A[j][i] = A[j*n + i] */
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    vmovsd  (%r13,%rax,8), %xmm1
    vmovsd  (%r10,%r15,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %r15
    jmp     .L2_j
.L2_sum_done:
    vmulss  %xmm13, %xmm0, %xmm0  /* beta * sum */
    vaddsd  (%r11,%r14,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r14,8)

    incq    %r14
    jmp     .L2_i
.L2_done:

    /* ---------- Step 3: w += alpha * A * x ---------- */
    xorl    %r14d, %r14d
.L3_i:
    cmpq    %r12, %r14
    jge     .L3_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdi   /* &A[i][0] */
    xorl    %r15d, %r15d          /* j = 0 */
.L3_j:
    cmpq    %r12, %r15
    jge     .L3_sum_done

    vmovsd  (%rdi,%r15,8), %xmm1
    vmovsd  (%r9,%r15,8),  %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %r15
    jmp     .L3_j
.L3_sum_done:
    vmulss  %xmm12, %xmm0, %xmm0  /* alpha * sum */
    vaddsd  (%r8,%r14,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r14,8)

    incq    %r14
    jmp     .L3_i
.L3_done:

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
