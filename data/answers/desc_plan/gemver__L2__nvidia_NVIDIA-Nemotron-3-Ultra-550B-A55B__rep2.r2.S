/* gemver.S - AVX2 implementation of the gemver kernel */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

.text
.global gemver
.type gemver, @function

gemver:
    /* ---------- Prologue ---------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movsd   %xmm0, (%rsp)       /* alpha */
    movsd   %xmm1, 8(%rsp)      /* beta */

    movq    %rdi, %rbx          /* n */
    movq    %rsi, %r12          /* A */
    movq    %rdx, %r13          /* u1 */
    movq    %rcx, %r14          /* v1 */
    movq    %r8,  %r15          /* u2 */
    movq    %r9,  %r10          /* v2 */

    movq    64(%rsp), %r8       /* w */
    movq    72(%rsp), %r9       /* x */
    movq    80(%rsp), %r11      /* y */
    movq    88(%rsp), %rdi      /* z */

    movq    %rbx, %rax
    salq    $3, %rax            /* n8 */

    /* ============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T
     * ============================================================ */
    movq    %rbx, %rcx
    andq    $-4, %rcx           /* n4 */
    movq    %rcx, %rsi          /* save n4 */

    xorq    %rdi, %rdi          /* i = 0 */
    movq    %r12, %rdx          /* row pointer */

.step1_outer:
    vmovsd  (%r13,%rdi,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd  (%r15,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq    %rcx, %rcx          /* j = 0 */
    cmpq    %rsi, %rcx
    je      .step1_scalar

.step1_vector:
    vmovupd (%r14,%rcx,8), %ymm2
    vmovupd (%r10,%rcx,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rdx,%rcx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %rsi, %rcx
    jne     .step1_vector

.step1_scalar:
    movq    %rbx, %rcx
    subq    %rsi, %rcx
    jz      .step1_next_row
    movq    %rsi, %r11          /* start index */

.step1_scalar_loop:
    movsd   (%r14,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r10,%r11,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%rdx,%r11,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rdx,%r11,8)
    incq    %r11
    decq    %rcx
    jne     .step1_scalar_loop

.step1_next_row:
    addq    %rax, %rdx
    incq    %rdi
    cmpq    %rbx, %rdi
    jne     .step1_outer

    /* ============================================================
     * Step 2: x = x + beta*A^T*y + z
     * ============================================================ */
    movsd   8(%rsp), %xmm1      /* beta */

    /* Use r8 for n4 (overwrite w pointer, save w? No, w not used until step 3) */
    movq    %rbx, %r8
    andq    $-4, %r8            /* r8 = n4 */

    /* Move z to r10 (free) so rdi can be index */
    movq    %rdi, %r10          /* r10 = z base */

    /* x += z */
    xorq    %rdi, %rdi          /* i = 0 */
    testq   %r8, %r8
    je      .step2_xz_scalar

.step2_xz_vector:
    vmovupd (%r9,%rdi,8), %ymm0     /* x */
    vmovupd (%r10,%rdi,8), %ymm1    /* z */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdi,8)
    addq    $4, %rdi
    cmpq    %r8, %rdi
    jne     .step2_xz_vector

.step2_xz_scalar:
    movq    %rbx, %rcx
    subq    %r8, %rcx
    jz      .step2_aty
    movq    %r8, %rdi          /* start index */

.step2_xz_scalar_loop:
    movsd   (%r9,%rdi,8), %xmm0
    addsd   (%r10,%rdi,8), %xmm0
    movsd   %xmm0, (%r9,%rdi,8)
    incq    %rdi
    decq    %rcx
    jne     .step2_xz_scalar_loop

    /* x += beta * A^T * y */
    /* Outer loop: j = 0..n-1 (rows of A) */
    movq    %rbx, %rcx          /* outer counter */
    xorq    %rdi, %rdi          /* j = 0 */
    movq    %r12, %rdx          /* A row pointer */

.step2_aty_outer:
    vmovsd  (%r11,%rdi,8), %xmm0    /* y[j] */
    mulsd   %xmm1, %xmm0
    vbroadcastsd %xmm0, %ymm0       /* factor */

    /* Inner loop: i = 0..n-1 step 4 */
    xorq    %rsi, %rsi          /* i = 0 */
    testq   %r8, %r8
    je      .step2_aty_scalar

.step2_aty_vector:
    vmovupd (%rdx,%rsi,8), %ymm1    /* A[j, i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%rsi,8), %ymm2     /* x[i..i+3] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    addq    $4, %rsi
    cmpq    %r8, %rsi
    jne     .step2_aty_vector

.step2_aty_scalar:
    movq    %rbx, %rsi
    subq    %r8, %rsi
    jz      .step2_aty_next_row
    movq    %r8, %r10         /* start index (r10=z, not needed here) */

.step2_aty_scalar_loop:
    movsd   (%rdx,%r10,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r9,%r10,8), %xmm2
    movsd   %xmm2, (%r9,%r10,8)
    incq    %r10
    decq    %rsi
    jne     .step2_aty_scalar_loop

.step2_aty_next_row:
    addq    %rax, %rdx
    incq    %rdi
    decq    %rcx
    jne     .step2_aty_outer

    /* ============================================================
     * Step 3: w = w + alpha * A * x
     * ============================================================ */
    movsd   (%rsp), %xmm0       /* alpha */

    /* r8 currently holds n4 (from step 2). w pointer was in r8 but overwritten. */
    /* w pointer is lost! Need to reload w from stack or save it. */
    /* Stack offset for w: 64(%rsp) but rsp changed? No, rsp unchanged since prologue. */
    /* But we have w at 64(%rsp) originally. Let's reload it. */
    movq    64(%rsp), %r8       /* restore w pointer */

    /* Recompute n4 in r10 (free) */
    movq    %rbx, %r10
    andq    $-4, %r10           /* r10 = n4 */

    xorq    %rsi, %rsi          /* i = 0 */
    movq    %r12, %rdx          /* A row pointer */

.step3_outer:
    vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator */

    xorq    %rcx, %rcx          /* j = 0 */
    testq   %r10, %r10
    je      .step3_scalar

.step3_vector:
    vmovupd (%rdx,%rcx,8), %ymm2    /* A[i, j..j+3] */
    vmovupd (%r9,%rcx,8), %ymm3     /* x[j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    cmpq    %r10, %rcx
    jne     .step3_vector

.step3_scalar:
    movq    %rbx, %rcx
    subq    %r10, %rcx
    jz      .step3_hsum
    movq    %r10, %r11        /* start index (r11=y, not needed in step 3) */

.step3_scalar_loop:
    movsd   (%rdx,%r11,8), %xmm2
    mulsd   (%r9,%r11,8), %xmm2
    addsd   %xmm2, %xmm4
    incq    %r11
    decq    %rcx
    jne     .step3_scalar_loop

.step3_hsum:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   /* xmm1[0] = sum */

    addsd   %xmm4, %xmm1          /* add scalar remainder */
    mulsd   %xmm0, %xmm1          /* * alpha */

    /* w[i] += result */
    movsd   (%r8,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8,%rsi,8)

    addq    %rax, %rdx
    incq    %rsi
    cmpq    %rbx, %rsi
    jne     .step3_outer

    /* ---------- Epilogue ---------- */
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
