/* mm2 implementation */
.section .text
.globl mm2
.type mm2, @function

mm2:
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Allocate local space (40 bytes) */
    subq $40, %rsp

    /* Store arguments that we need later in local slots */
    vmovsd %xmm0, 24(%rsp)         /* alpha */
    vmovsd %xmm1, 32(%rsp)         /* beta  */

    /* Move dimensions to callee-saved registers */
    movq %rdi, %r15                /* ni */
    movq %rsi, %r12                /* nj */
    movq %rdx, %r13                /* nk */
    movq %rcx, %r14                /* nl */

    /* A is in r9 originally, move to rdi */
    movq %r9, %rdi                 /* A pointer */

    /* Load B, C, D from stack and save C, D locally */
    /* After pushes + sub, offsets: 88 = B, 96 = C, 104 = D */
    movq 88(%rsp), %r9             /* B */
    movq 96(%rsp), %r10            /* C */
    movq %r10, 8(%rsp)             /* save C */
    movq 104(%rsp), %r11           /* D */
    movq %r11, 16(%rsp)            /* save D */

    /* also save nl in local slot for later */
    movq %r14, 0(%rsp)

    /* ============ First loop: tmp = alpha * A * B ============ */
    xorl %ebx, %ebx                /* i = 0 */
.L_i_loop:
    cmpq %r15, %rbx                /* if i >= ni, done */
    jge .L_i_done

    /* rsi = &A[i][0] */
    movq %rbx, %rax
    imulq %r13, %rax               /* i * nk */
    leaq (%rdi,%rax,8), %rsi

    /* loop over j */
    xorl %edx, %edx                /* j = 0 */
.L_j_loop:
    /* if (j+4) <= nj, vector path */
    leaq 4(%rdx), %rax
    cmpq %r12, %rax
    jg .L_j_rem

    /* tmp_ptr = tmp + i*nj + j */
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rdx, %rax
    leaq (%r8,%rax,8), %r10        /* tmp_ptr */

    /* acc = 0 */
    vxorpd %ymm0, %ymm0, %ymm0

    /* k = 0 */
    xorl %r11d, %r11d
.L_k_loop:
    cmpq %r13, %r11                /* k >= nk ? */
    jge .L_k_done

    /* a = alpha * A[i][k] */
    vmovsd (%rsi,%r11,8), %xmm1
    vmovsd 24(%rsp), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1     /* a */
    vbroadcastsd %xmm1, %ymm1      /* broadcast a */

    /* load B[k][j..j+3] */
    movq %r11, %rax
    imulq %r12, %rax               /* k*nj */
    addq %rdx, %rax
    leaq (%r9,%rax,8), %r14        /* ptr to B[k][j] */
    vmovupd (%r14), %ymm2

    /* acc += a * B */
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %r11
    jmp .L_k_loop
.L_k_done:
    /* store tmp[i][j..j+3] */
    vmovupd %ymm0, (%r10)

    addq $4, %rdx
    jmp .L_j_loop

.L_j_rem:
    /* scalar remainder for j */
    movq %rdx, %rcx                /* j */
.L_j_rem_loop:
    cmpq %r12, %rcx
    jge .L_j_rem_done

    /* tmp_ptr */
    movq %rbx, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    leaq (%r8,%rax,8), %r10

    /* acc = 0 */
    vxorpd %xmm0, %xmm0, %xmm0

    /* k = 0 */
    xorl %r11d, %r11d
.L_rem_k_loop:
    cmpq %r13, %r11
    jge .L_rem_k_done

    /* a = alpha * A[i][k] */
    vmovsd (%rsi,%r11,8), %xmm1
    vmovsd 24(%rsp), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1

    /* B[k][j] */
    movq %r11, %rax
    imulq %r12, %rax
    addq %rcx, %rax
    vmovsd (%r9,%rax,8), %xmm2

    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    incq %r11
    jmp .L_rem_k_loop
.L_rem_k_done:
    vmovsd %xmm0, (%r10)           /* store tmp[i][j] */

    incq %rcx
    jmp .L_j_rem_loop
.L_j_rem_done:

    incq %rbx                       /* i++ */
    jmp .L_i_loop
.L_i_done:

    /* ============ Second loop: D = beta*D + tmp * C ============ */
    /* reload C, D, nl */
    movq 8(%rsp), %r10              /* C */
    movq 16(%rsp), %r11             /* D */
    movq 0(%rsp), %r14              /* nl */

    xorl %ebx, %ebx                 /* i = 0 */
.L2_i_loop:
    cmpq %r15, %rbx
    jge .L2_done

    /* rsi = &D[i][0] */
    movq %rbx, %rax
    imulq %r14, %rax
    leaq (%r11,%rax,8), %rsi

    /* rdi = &tmp[i][0] */
    movq %rbx, %rax
    imulq %r12, %rax
    leaq (%r8,%rax,8), %rdi

    /* j loop */
    xorl %edx, %edx                 /* j = 0 */
.L2_j_loop:
    leaq 4(%rdx), %rax
    cmpq %r14, %rax
    jg .L2_j_rem

    /* acc = beta * D[i][j..j+3] */
    vmovupd (%rsi,%rdx,8), %ymm0
    vmovsd 32(%rsp), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd %ymm3, %ymm0, %ymm0

    /* k loop over nj */
    xorl %ecx, %ecx                 /* k = 0 */
.L2_k_loop:
    cmpq %r12, %rcx
    jge .L2_k_done

    /* t = tmp[i][k] */
    vmovsd (%rdi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* load C[k][j..j+3] */
    movq %rcx, %rax
    imulq %r14, %rax                /* k*nl */
    addq %rdx, %rax
    leaq (%r10,%rax,8), %r9
    vmovupd (%r9), %ymm2

    /* acc += t * C */
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %rcx
    jmp .L2_k_loop
.L2_k_done:
    vmovupd %ymm0, (%rsi,%rdx,8)    /* store D[i][j..j+3] */

    addq $4, %rdx
    jmp .L2_j_loop

.L2_j_rem:
    /* scalar remainder */
    movq %rdx, %rcx                 /* j */
.L2_j_rem_loop:
    cmpq %r14, %rcx
    jge .L2_j_rem_done

    /* acc = beta * D[i][j] */
    vmovsd (%rsi,%rcx,8), %xmm0
    vmovsd 32(%rsp), %xmm3
    vmulsd %xmm3, %xmm0, %xmm0

    /* k loop */
    xorl %eax, %eax                 /* k = 0 */
.L2_rem_k_loop:
    cmpq %r12, %rax
    jge .L2_rem_k_done

    /* t = tmp[i][k] */
    vmovsd (%rdi,%rax,8), %xmm1

    /* C[k][j] */
    movq %rax, %r9
    imulq %r14, %r9
    addq %rcx, %r9
    vmovsd (%r10,%r9,8), %xmm2

    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    incq %rax
    jmp .L2_rem_k_loop
.L2_rem_k_done:
    vmovsd %xmm0, (%rsi,%rcx,8)     /* store D[i][j] */

    incq %rcx
    jmp .L2_j_rem_loop
.L2_j_rem_done:

    incq %rbx
    jmp .L2_i_loop
.L2_done:

    /* epilogue */
    vzeroupper
    addq $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    retq

.size mm2, .-mm2
