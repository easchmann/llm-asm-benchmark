/* gesummv: y = alpha * (A x) + beta * (B x) */
/* x86-64, AT&T syntax, System V calling convention */

.globl gesummv
.type gesummv, @function

.text

gesummv:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved / free registers */
    movq  %rdi, %r12        /* n        */
    movq  %rsi, %r13        /* A        */
    movq  %rdx, %r14        /* B        */
    movq  %rcx, %r15        /* tmp      */
    movq  %r8,  %rbx        /* x        */
    movq  %r9,  %rbp        /* y        */
    vmovsd %xmm0, %xmm8     /* α        */
    vmovsd %xmm1, %xmm9     /* β        */

    testq %r12, %r12
    jle   .Lexit             /* if n <= 0 return */

    xorq  %r11, %r11         /* i = 0 */

.Louter_loop:
    /* row = i * n, also multiply by 8 for double size */
    movq  %r11, %rax
    imulq %r12, %rax
    leaq  (%r13,%rax,8), %rsi   /* rowA = &A[i][0] */
    leaq  (%r14,%rax,8), %rdx   /* rowB = &B[i][0] */

    /* Vector accumulation of A·x and B·x */
    vxorpd %ymm10, %ymm10, %ymm10  /* accA = 0 */
    vxorpd %ymm11, %ymm11, %ymm11  /* accB = 0 */
    vxorpd %xmm14, %xmm14, %xmm14  /* tailA = 0 */
    vxorpd %xmm15, %xmm15, %xmm15  /* tailB = 0 */

    /* vector_end = n & ~3 (multiples of 4) */
    movq  %r12, %rcx
    andq  $-4, %rcx

    xorq  %r8, %r8           /* j = 0 */

.Lvec_loop:
    cmpq  %rcx, %r8
    jge   .Lvec_done

    /* A·x for 4 elements */
    vmovupd (%rsi,%r8,8), %ymm0
    vmovupd (%rbx,%r8,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm10, %ymm10

    /* B·x for 4 elements */
    vmovupd (%rdx,%r8,8), %ymm0
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm11, %ymm11

    addq $4, %r8
    jmp  .Lvec_loop

.Lvec_done:
    /* Tail (0..3 remaining elements) */
    cmpq  %r12, %r8
    jge   .Lrow_done

.Ltail_loop:
    /* A·x scalar */
    vmovsd (%rsi,%r8,8), %xmm0
    vmovsd (%rbx,%r8,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm14, %xmm14

    /* B·x scalar */
    vmovsd (%rdx,%r8,8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm15, %xmm15

    incq  %r8
    cmpq  %r12, %r8
    jl    .Ltail_loop

.Lrow_done:
    /* Reduce vector accumulator for A */
    vextractf128 $1, %ymm10, %xmm1
    vaddpd %xmm1, %xmm10, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm14, %xmm0, %xmm0    /* tmp_val = Σ A[i][j]·x[j] */

    /* Reduce vector accumulator for B */
    vextractf128 $1, %ymm11, %xmm1
    vaddpd %xmm1, %xmm11, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm15, %xmm1, %xmm1    /* y_val   = Σ B[i][j]·x[j] */

    /* tmp[i] = tmp_val */
    vmovsd %xmm0, (%r15,%r11,8)

    /* y[i] = α*tmp_val + β*y_val */
    vmovsd %xmm8, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm9, %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp,%r11,8)

    incq  %r11
    cmpq  %r12, %r11
    jl    .Louter_loop

.Lexit:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size gesummv, .-gesummv
