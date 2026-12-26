    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* Preserve callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load r from stack (after 6 pushes: 8+48 = 56(%rsp)) */
    movq 56(%rsp), %r15     /* r */

    /* Save arguments in callee-saved/persistent registers */
    movq %rdi, %r12         /* m */
    movq %rsi, %r13         /* n */
    movq %rdx, %r14         /* A */
    movq %rcx, %rbx         /* s */
    movq %r8,  %rbp         /* q */
    /* r9 already holds p */

    /* Zero s[0..m-1] = 0 */
    cld
    xorl %eax, %eax
    movq %rbx, %rdi
    movq %r12, %rcx
    rep stosq

    /* Outer loop over rows */
    xorl %esi, %esi         /* i = 0 */

.Lrow_loop:
    cmpq %r13, %rsi
    jae .Ldone

    /* Broadcast r[i] */
    vbroadcastsd (%r15), %ymm1
    vmovsd (%r15), %xmm5    /* scalar r[i] for tail */

    /* Accumulators for dot product */
    vxorpd %ymm2, %ymm2, %ymm2   /* vector accumulator */
    vxorpd %xmm4, %xmm4, %xmm4   /* scalar tail accumulator */

    /* Inner loop over columns */
    xorl %r8d, %r8d         /* j = 0 */
    movq %r12, %r10
    subq $4, %r10           /* m - 4 */
    cmpq $0, %r10
    jl .Ltail

.Lvector_loop:
    /* Load A[j..j+3] and p[j..j+3] */
    vmovupd (%r14,%r8,8), %ymm3
    vmovupd (%r9,%r8,8), %ymm0

    /* q dot product accumulation */
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2

    /* s[j..j+3] += r[i] * A[j..j+3] */
    vmulpd %ymm1, %ymm3, %ymm6
    vmovupd (%rbx,%r8,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rbx,%r8,8)

    addq $4, %r8
    cmpq %r10, %r8
    jle .Lvector_loop

.Ltail:
    cmpq %r12, %r8
    jge .Lrow_end

.Lscalar_loop:
    /* q contribution */
    movsd (%r14,%r8,8), %xmm0
    movsd (%r9,%r8,8), %xmm3
    mulsd %xmm3, %xmm0
    addsd %xmm0, %xmm4

    /* s[j] += r[i] * A[j] */
    movsd (%r14,%r8,8), %xmm0
    mulsd %xmm5, %xmm0
    movsd (%rbx,%r8,8), %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rbx,%r8,8)

    incq %r8
    cmpq %r12, %r8
    jl .Lscalar_loop

.Lrow_end:
    /* Reduce ymm2 to a scalar */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd %xmm1, %xmm2, %xmm0
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm4, %xmm0
    movsd %xmm0, (%rbp)     /* q[i] = sum */

    /* Advance row pointer and scalar pointers */
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %r14         /* A += m * 8 */
    addq $8, %r15           /* r++ */
    addq $8, %rbp           /* q++ */
    incq %rsi               /* i++ */
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
