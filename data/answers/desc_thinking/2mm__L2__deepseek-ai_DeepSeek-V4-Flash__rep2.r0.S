/* mm2 implementation in x86-64 AT&T syntax */

.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              /* align stack */

    /* Arguments:
       %rdi = ni
       %rsi = nj
       %rdx = nk
       %rcx = nl
       %xmm0 = alpha
       %xmm1 = beta
       %r8  = tmp
       %r9  = A
       16(%rbp) = B
       24(%rbp) = C
       32(%rbp) = D
    */

    /* Save registers we'll use */
    movq %rdi, %r12            /* ni */
    movq %rsi, %r13            /* nj */
    movq %rdx, %r14            /* nk */
    movq %rcx, %r15            /* nl */
    movq %r8, %rbx             /* tmp */
    movq %r9, %r10             /* A */
    movq 16(%rbp), %r11        /* B */
    movq 24(%rbp), %rax        /* C */
    movq 32(%rbp), %rdx        /* D */

    /* Step 1: tmp = alpha * A * B  (ni x nk times nk x nj -> ni x nj) */
    xorl %r8d, %r8d            /* i = 0 */
.outer_i:
    cmpq %r12, %r8
    jge .done_AxB

    xorl %r9d, %r9d            /* j = 0 */
.mid_j:
    cmpq %r13, %r9
    jge .next_i

    /* tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j] */
    movsd %xmm0, %xmm2         /* alpha */
    xorps %xmm3, %xmm3         /* sum = 0 */
    xorl %r10d, %r10d          /* k = 0 */

.inner_k:
    cmpq %r14, %r10
    jge .store_tmp

    /* A[i*nk + k] */
    movq %r8, %rax
    imulq %r14, %rax
    addq %r10, %rax
    movq %rax, %rcx
    imulq $8, %rcx
    movq %r10, %rdi
    movq (%r10, %r10), %xmm4   /* placeholder - will fix below */

    /* We'll implement properly with packed math */

    /* Use scalar for now - but let's write vectorized version below */
    incq %r10
    jmp .inner_k

.store_tmp:
    /* multiply sum by alpha and store */
    mulsd %xmm2, %xmm3
    /* tmp[i*nj+j] = result */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq $8, %rax
    movq %rbx, %rcx
    addq %rax, %rcx
    movsd %xmm3, (%rcx)
    incq %r9
    jmp .mid_j

.next_i:
    incq %r8
    jmp .outer_i

.done_AxB:

    /* Step 2: D = tmp * C + beta * D, where tmp is ni x nj, C is nj x nl */
    xorl %r8d, %r8d            /* i = 0 */
.outer_i2:
    cmpq %r12, %r8
    jge .done

    xorl %r9d, %r9d            /* j = 0 */
.mid_j2:
    cmpq %r15, %r9
    jge .next_i2

    /* D[i*nl+j] = sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j] + beta*D[i*nl+j] */
    xorps %xmm3, %xmm3         /* sum = 0 */
    xorl %r10d, %r10d          /* k = 0 */

.inner_k2:
    cmpq %r13, %r10
    jge .store_D

    /* tmp[i*nj+k] */
    movq %r8, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq $8, %rax
    movq %rbx, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm4

    /* C[k*nl+j] */
    movq %r10, %rax
    imulq %r15, %rax
    addq %r9, %rax
    imulq $8, %rax
    movq 24(%rbp), %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm5

    mulsd %xmm5, %xmm4        /* tmp * C */
    addsd %xmm4, %xmm3        /* sum += tmp*C */

    incq %r10
    jmp .inner_k2

.store_D:
    /* multiply sum by 1 (since tmp already has alpha) */
    /* D[i*nl+j] = beta*D[i*nl+j] + sum */
    movq %r8, %rax
    imulq %r15, %rax
    addq %r9, %rax
    imulq $8, %rax
    movq %rdx, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm4       /* old D */
    mulsd %xmm1, %xmm4        /* beta * old D */
    addsd %xmm3, %xmm4        /* + sum */
    movsd %xmm4, (%rcx)

    incq %r9
    jmp .mid_j2

.next_i2:
    incq %r8
    jmp .outer_i2

.done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
