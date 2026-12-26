/* mm2 - computes D = alpha A B C + beta D */
.text
.globl mm2
.type mm2, @function

mm2:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    /* Save arguments */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */

    movsd %xmm0, -8(%rbp)    /* alpha */
    movsd %xmm1, -16(%rbp)   /* beta */

    movq 16(%rbp), %rbx      /* tmp */
    movq 24(%rbp), %r8       /* A */
    movq 32(%rbp), %r9       /* B */
    movq 40(%rbp), %r10      /* C */
    movq 48(%rbp), %r11      /* D */

    /* Phase 1: tmp = alpha * A * B */
    xorq %rdi, %rdi          /* i = 0 */
.L_ph1_i:
    cmpq %r12, %rdi
    jge .L_ph1_end

    xorq %rsi, %rsi          /* j = 0 */
.L_ph1_j:
    cmpq %r13, %rsi
    jge .L_ph1_next_i

    xorps %xmm0, %xmm0       /* sum = 0.0 */
    xorq %rdx, %rdx          /* k = 0 */
.L_ph1_k:
    cmpq %r14, %rdx
    jge .L_ph1_done_k

    /* sum += A[i*nk + k] * B[k*nj + j] */
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r8, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1

    movq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %r9, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L_ph1_k
.L_ph1_done_k:

    mulsd -8(%rbp), %xmm0    /* * alpha */

    /* tmp[i*nj + j] = sum */
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %rbx, %rcx
    addq %rax, %rcx
    movsd %xmm0, (%rcx)

    incq %rsi
    jmp .L_ph1_j
.L_ph1_next_i:
    incq %rdi
    jmp .L_ph1_i
.L_ph1_end:

    /* Phase 2: scale D by beta */
    xorq %rdi, %rdi          /* i = 0 */
.L_scale_i:
    cmpq %r12, %rdi
    jge .L_scale_end

    xorq %rsi, %rsi          /* l = 0 */
.L_scale_l:
    cmpq %r15, %rsi
    jge .L_scale_next_i

    /* D[i*nl + l] *= beta */
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %r11, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm0
    mulsd -16(%rbp), %xmm0
    movsd %xmm0, (%rcx)

    incq %rsi
    jmp .L_scale_l
.L_scale_next_i:
    incq %rdi
    jmp .L_scale_i
.L_scale_end:

    /* Phase 3: D += tmp * C */
    xorq %rdi, %rdi          /* i = 0 */
.L_acc_i:
    cmpq %r12, %rdi
    jge .L_acc_end

    xorq %rsi, %rsi          /* j = 0 */
.L_acc_j:
    cmpq %r13, %rsi
    jge .L_acc_next_i

    /* tmp_val = tmp[i*nj + j] */
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    shlq $3, %rax
    movq %rbx, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm0      /* tmp_val */

    xorq %rdx, %rdx          /* l = 0 */
.L_acc_l:
    cmpq %r15, %rdx
    jge .L_acc_j_next

    /* D[i*nl + l] += tmp_val * C[j*nl + l] */
    movq %rsi, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r10, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1
    mulsd %xmm0, %xmm1

    movq %rdi, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movq %r11, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rcx)

    incq %rdx
    jmp .L_acc_l
.L_acc_j_next:
    incq %rsi
    jmp .L_acc_j
.L_acc_next_i:
    incq %rdi
    jmp .L_acc_i
.L_acc_end:

    /* Epilogue */
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
