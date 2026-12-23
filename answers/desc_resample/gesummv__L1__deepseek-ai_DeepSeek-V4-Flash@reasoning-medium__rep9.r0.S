/* gesummv: y[i] = alpha * sum_j A[i][j] * x[j] + beta * sum_j B[i][j] * x[j] */
.globl gesummv
.type gesummv, @function

gesummv:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments into dedicated registers */
    movq  %rdi, %r10            /* n */
    movq  %rcx, %r11            /* A */
    movq  %r8,  %r12            /* B */
    movq  %r9,  %r13            /* tmp */
    /* x and y are on stack; adjust offsets after 5 pushes */
    movq  48(%rsp), %r14        /* x */
    movq  56(%rsp), %r15        /* y */

    /* Preserve alpha and beta in xmm6, xmm7 */
    movapd %xmm0, %xmm6
    movapd %xmm1, %xmm7

    /* Outer loop over rows */
    xorl %ebx, %ebx             /* i = 0 */
.Louter:
    cmpq %r10, %rbx
    jge  .Ldone

    /* Row offset = i * n * 8 */
    movq %rbx, %rax
    imulq %r10, %rax
    shlq  $3, %rax
    leaq  (%r11,%rax), %rdx     /* A_row = A + offset */
    leaq  (%r12,%rax), %rcx     /* B_row = B + offset */

    /* Zero accumulators */
    xorpd %xmm2, %xmm2          /* scalar sumA (for scalar remainder) */
    xorpd %xmm3, %xmm3          /* scalar sumB */
    vpxor %ymm0, %ymm0, %ymm0   /* vector sumA */
    vpxor %ymm1, %ymm1, %ymm1   /* vector sumB */

    /* Inner loop over columns */
    xorl %esi, %esi             /* j = 0 */
    cmpq  $4, %r10
    jl    .Lscalar_prep         /* if n < 4, skip vector loop */

.Lvec_loop:
    /* while (j <= n-4) */
    leaq -4(%r10), %rax
    cmpq %rax, %rsi
    ja   .Lvec_done

    /* Process 4 columns: j, j+1, j+2, j+3 */
    movq %rsi, %rax
    shlq $3, %rax               /* j*8 */

    vmovupd (%r14,%rax), %ymm4  /* x[j..j+3] */
    vmovupd (%rdx,%rax), %ymm2  /* A_row[j..j+3] */
    vmulpd %ymm4, %ymm2, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    vmovupd (%rcx,%rax), %ymm3  /* B_row[j..j+3] */
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    addq $4, %rsi
    jmp  .Lvec_loop

.Lvec_done:
    /* Reduce vector sumA -> xmm4, add to scalar sumA */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    /* Reduce vector sumB -> xmm5, add to scalar sumB */
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm1, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3

    /* Scalar remainder (handles leftover columns and n < 4) */
.Lscalar_loop:
    cmpq %r10, %rsi
    jge  .Lend_inner

    movq %rsi, %rax
    shlq $3, %rax               /* j*8 */
    movsd (%r14,%rax), %xmm4    /* x[j] */
    movsd (%rdx,%rax), %xmm5    /* A_row[j] */
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2          /* sumA += A*x */

    movsd (%rcx,%rax), %xmm5    /* B_row[j] */
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3          /* sumB += B*x */

    incq %rsi
    jmp  .Lscalar_loop

.Lscalar_prep:
    /* n < 4: start scalar loop directly */
    jmp .Lscalar_loop

.Lend_inner:
    /* tmp[i] = sumA */
    movq %rbx, %rax
    shlq $3, %rax               /* i*8 */
    movsd %xmm2, (%r13,%rax)

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd %xmm6, %xmm2          /* alpha * sumA */
    mulsd %xmm7, %xmm3          /* beta * sumB */
    addsd %xmm3, %xmm2          /* alpha*sumA + beta*sumB */
    movsd %xmm2, (%r15,%rax)    /* y[i] */

    incq %rbx
    jmp  .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
