/* mm2 function in x86-64 AT&T assembly */
.globl mm2
.text

mm2:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load B, C, D from stack (after pushes) */
    movq 56(%rsp), %r9    /* B */
    movq 64(%rsp), %r10   /* C */
    movq 72(%rsp), %r11   /* D */

    /* Move integer arguments to callee-saved registers */
    movq %rdi, %rbx       /* ni */
    movq %rsi, %rbp       /* nj */
    movq %rdx, %r12       /* nk */
    movq %rcx, %r13       /* nl */

    /* Save tmp and A before clobbering caller-saved registers */
    movq %r8, %r14        /* tmp */
    movq %r9, %r15        /* A */

    /* Save alpha and beta */
    movsd %xmm0, %xmm8    /* alpha */
    movsd %xmm1, %xmm9    /* beta */

    /* ===== First loop: compute tmp = alpha*A*B ===== */
    xorl %ecx, %ecx       /* i = 0 */
.Li1_loop:
    cmpq %rbx, %rcx
    jge .Li1_end

    /* A_row = A + i*nk */
    movq %rcx, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %rsi

    /* tmp_row = tmp + i*nj */
    movq %rcx, %rax
    imulq %rbp, %rax
    leaq (%r14,%rax,8), %rdi

    xorl %edx, %edx       /* j = 0 */
.Lj1_loop:
    cmpq %rbp, %rdx
    jge .Lj1_end

    /* sum = 0.0 */
    xorpd %xmm0, %xmm0

    xorl %r8d, %r8d       /* k = 0 */
.Lk1_loop:
    cmpq %r12, %r8
    jge .Lk1_end

    /* xmm1 = A_row[k] * alpha */
    movsd (%rsi,%r8,8), %xmm1
    mulsd %xmm8, %xmm1

    /* B offset = k*nj + j */
    movq %r8, %rax
    imulq %rbp, %rax
    addq %rdx, %rax

    /* xmm2 = B[offset] */
    movsd (%r9,%rax,8), %xmm2
    mulsd %xmm1, %xmm2    /* xmm2 = alpha*A*B */
    addsd %xmm2, %xmm0    /* sum += xmm2 */

    incq %r8
    jmp .Lk1_loop
.Lk1_end:
    /* tmp_row[j] = sum */
    movsd %xmm0, (%rdi,%rdx,8)

    incq %rdx
    jmp .Lj1_loop
.Lj1_end:
    incq %rcx
    jmp .Li1_loop
.Li1_end:

    /* ===== Second loop: update D = beta*D + tmp*C ===== */
    xorl %ecx, %ecx       /* i = 0 */
.Li2_loop:
    cmpq %rbx, %rcx
    jge .Li2_end

    /* tmp_row = tmp + i*nj */
    movq %rcx, %rax
    imulq %rbp, %rax
    leaq (%r14,%rax,8), %rsi

    /* D_row = D + i*nl */
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r11,%rax,8), %rdi

    xorl %edx, %edx       /* j = 0 */
.Lj2_loop:
    cmpq %r13, %rdx
    jge .Lj2_end

    /* xmm0 = beta * D_row[j] */
    movsd (%rdi,%rdx,8), %xmm0
    mulsd %xmm9, %xmm0

    xorl %r8d, %r8d       /* k = 0 */
.Lk2_loop:
    cmpq %rbp, %r8
    jge .Lk2_end

    /* xmm1 = tmp_row[k] */
    movsd (%rsi,%r8,8), %xmm1

    /* C offset = k*nl + j */
    movq %r8, %rax
    imulq %r13, %rax
    addq %rdx, %rax

    /* xmm2 = C[offset] */
    movsd (%r10,%rax,8), %xmm2
    mulsd %xmm1, %xmm2    /* xmm2 = tmp*C */
    addsd %xmm2, %xmm0    /* sum += xmm2 */

    incq %r8
    jmp .Lk2_loop
.Lk2_end:
    /* D_row[j] = sum */
    movsd %xmm0, (%rdi,%rdx,8)

    incq %rdx
    jmp .Lj2_loop
.Lj2_end:
    incq %rcx
    jmp .Li2_loop
.Li2_end:

    /* Restore callee-saved registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
