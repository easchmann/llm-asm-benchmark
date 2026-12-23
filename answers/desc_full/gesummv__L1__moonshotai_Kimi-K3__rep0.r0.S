    .text
    .p2align 4
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rdi, %r12          /* r12 = n */
    movq %r12, %r13
    andq $-4, %r13           /* r13 = n rounded down to a multiple of 4 */

    xorq %rbx, %rbx          /* i = 0 */
.Lrow_loop:
    cmpq %r12, %rbx
    jae .Ldone

    movq %rbx, %rax
    imulq %r12, %rax
    shlq $3, %rax            /* rax = byte offset of row i */
    leaq (%rsi,%rax), %r10   /* r10 = &A[i][0] */
    leaq (%rdx,%rax), %r11   /* r11 = &B[i][0] */

    xorq %rax, %rax          /* j = 0 */
    vxorps %ymm4, %ymm4, %ymm4   /* tmp accumulator */
    vxorps %ymm5, %ymm5, %ymm5   /* y accumulator */

.Lvec_loop:
    cmpq %r13, %rax
    jae .Lvec_done

    vmovupd (%r8,%rax,8), %ymm6    /* x[j..j+3] */
    vmovupd (%r10,%rax,8), %ymm7   /* A[i][j..j+3] */
    vmulpd %ymm6, %ymm7, %ymm7
    vaddpd %ymm7, %ymm4, %ymm4

    vmovupd (%r11,%rax,8), %ymm7   /* B[i][j..j+3] */
    vmulpd %ymm6, %ymm7, %ymm7
    vaddpd %ymm7, %ymm5, %ymm5

    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    /* horizontal sum of ymm4 into xmm4[0] */
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4

    /* horizontal sum of ymm5 into xmm5[0] */
    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5

    cmpq %r12, %rax
    jae .Ltail_done

.Ltail_loop:
    vmovsd (%r8,%rax,8), %xmm6     /* x[j] */
    vmovsd (%r10,%rax,8), %xmm7    /* A[i][j] */
    vmulsd %xmm6, %xmm7, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4

    vmovsd (%r11,%rax,8), %xmm7    /* B[i][j] */
    vmulsd %xmm6, %xmm7, %xmm7
    vaddsd %xmm7, %xmm5, %xmm5

    addq $1, %rax
    cmpq %r12, %rax
    jb .Ltail_loop

.Ltail_done:
    vmovsd %xmm4, (%rcx,%rbx,8)    /* tmp[i] */

    vmulsd %xmm4, %xmm0, %xmm6     /* alpha * tmp[i] */
    vmulsd %xmm5, %xmm1, %xmm7     /* beta * y[i] */
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r9,%rbx,8)     /* y[i] */

    addq $1, %rbx
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
