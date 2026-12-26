/* heat3d implementation in x86-64 assembly (AT&T syntax) */

    .section .rodata
    .align 8
.LC0:
    .double 0.25
    .align 8
.LC1:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save parameters */
    movq %rdi, %r12          /* tsteps */
    movq %rsi, %r13          /* n */
    movq %rdx, %r14          /* A */
    movq %rcx, %r15          /* B */

    /* n2 = n * n */
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx          /* rbx = n2 */

    /* tsteps loop */
    testq %r12, %r12
    jle .Ldone

.Ltloop:
    /* A -> B */
    movq %r14, %rdi
    movq %r15, %rsi
    UPDATE_A_TO_B:
    /* ------------------------------------------------------------ */
    /* update inner block using macro (expanded inline)             */
    /* uses:                                                       */
    /*   rdi = source base, rsi = dest base                        */
    /*   r13 = n, rbx = n2                                        */
    /* ------------------------------------------------------------ */
    movsd .LC0(%rip), %xmm14
    movsd .LC1(%rip), %xmm15

    movq $1, %r8            /* i = 1 */
    movq %r13, %r9
    subq $2, %r9            /* n-2 */
    cmpq %r9, %r8
    jg .Lupdate_done_0

.Li_loop_0:
    movq $1, %r11           /* j = 1 */
.Lj_loop_0:
    /* compute offset_ij = i*n2 + j*n */
    movq %r8, %rax
    imulq %rbx, %rax
    movq %r11, %rdx
    imulq %r13, %rdx
    addq %rdx, %rax         /* rax = offset_ij */

    /* base pointers */
    leaq (%rdi,%rax), %rdx  /* rdx = src_base */
    leaq (%rsi,%rax), %rcx  /* rcx = dst_base */

    /* k loop */
    movq $1, %r10           /* k = 1 */
    movq %r13, %r9
    subq $2, %r9            /* n-2 */
.Lk_loop_0:
    cmpq %r9, %r10
    jg .Lend_k_loop_0

    /* load center, left, right */
    movsd (%rdx,%r10,8), %xmm0
    movsd -8(%rdx,%r10,8), %xmm1
    movsd 8(%rdx,%r10,8), %xmm2

    /* up: A[(i-1)*n2 + j*n + k] */
    movq %r8, %rax
    subq $1, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm3

    /* down: A[(i+1)*n2 + j*n + k] */
    movq %r8, %rax
    addq $1, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm4

    /* j-1: A[i*n2 + (j-1)*n + k] */
    movq %r8, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    subq $1, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm5

    /* j+1: A[i*n2 + (j+1)*n + k] */
    movq %r8, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    addq $1, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm6

    /* compute new value */
    mulsd %xmm14, %xmm0      /* 0.25 * center */
    addsd %xmm2, %xmm1       /* sum */
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm15, %xmm1      /* 0.125 * sum */
    addsd %xmm1, %xmm0       /* + 0.25*center */
    movsd %xmm0, (%rcx,%r10,8) /* store to dest */

    incq %r10
    jmp .Lk_loop_0
.Lend_k_loop_0:

    incq %r11
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jle .Lj_loop_0

    incq %r8
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jle .Li_loop_0

.Lupdate_done_0:
    /* ------------------------------------------------------------ */

    /* B -> A */
    movq %r15, %rdi
    movq %r14, %rsi
    UPDATE_B_TO_A:
    /* ------------------------------------------------------------ */
    /* same code, second expansion                                 */
    movsd .LC0(%rip), %xmm14
    movsd .LC1(%rip), %xmm15

    movq $1, %r8
    movq %r13, %r9
    subq $2, %r9
    cmpq %r9, %r8
    jg .Lupdate_done_1

.Li_loop_1:
    movq $1, %r11
.Lj_loop_1:
    movq %r8, %rax
    imulq %rbx, %rax
    movq %r11, %rdx
    imulq %r13, %rdx
    addq %rdx, %rax

    leaq (%rdi,%rax), %rdx
    leaq (%rsi,%rax), %rcx

    movq $1, %r10
    movq %r13, %r9
    subq $2, %r9
.Lk_loop_1:
    cmpq %r9, %r10
    jg .Lend_k_loop_1

    movsd (%rdx,%r10,8), %xmm0
    movsd -8(%rdx,%r10,8), %xmm1
    movsd 8(%rdx,%r10,8), %xmm2

    movq %r8, %rax
    subq $1, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm3

    movq %r8, %rax
    addq $1, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm4

    movq %r8, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    subq $1, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm5

    movq %r8, %rax
    imulq %rbx, %rax
    movq %r11, %rbp
    addq $1, %rbp
    imulq %r13, %rbp
    addq %rbp, %rax
    addq %r10, %rax
    leaq (%rdi,%rax,8), %rax
    movsd (%rax), %xmm6

    mulsd %xmm14, %xmm0
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%r10,8)

    incq %r10
    jmp .Lk_loop_1
.Lend_k_loop_1:

    incq %r11
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jle .Lj_loop_1

    incq %r8
    movq %r13, %rax
    subq $2, %rax
    cmpq %rax, %r8
    jle .Li_loop_1

.Lupdate_done_1:
    /* ------------------------------------------------------------ */

    decq %r12
    jnz .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size heat3d, .-heat3d
