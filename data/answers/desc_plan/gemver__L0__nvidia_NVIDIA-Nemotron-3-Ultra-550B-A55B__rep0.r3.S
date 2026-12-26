.section .text
.align 32
.globl gemver
.type gemver, @function

gemver:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers.
     * System V AMD64 calling convention:
     *   RDI = n, XMM0 = alpha, XMM1 = beta
     *   RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
     *   Stack: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
     * ----------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save alpha and beta on stack (16 bytes) */
    subq    $16, %rsp
    vmovsd  %xmm0, (%rsp)          /* save alpha */
    vmovsd  %xmm1, 8(%rsp)         /* save beta */

    /* Load stack arguments (offsets adjusted for 6 pushes + 16 bytes) */
    movq    72(%rsp), %r10         /* R10 = w */
    movq    80(%rsp), %r11         /* R11 = x */
    movq    88(%rsp), %r12         /* R12 = y */
    movq    96(%rsp), %r13         /* R13 = z */

    /* Set up loop invariants in callee-saved registers */
    movq    %rdi, %r14             /* R14 = n */
    movq    %r14, %r15
    shlq    $3, %r15               /* R15 = stride_A = n * 8 */

    /* =============================================================
     * Phase 1: A += u1*v1^T + u2*v2^T
     *   for i = 0..n-1:
     *       u1_i = u1[i]; u2_i = u2[i]
     *       for j = 0..n-1:
     *           A[i,j] += u1_i*v1[j] + u2_i*v2[j]
     * =========================================================== */
    movq    %rsi, %rdi             /* RDI = row pointer into A (starts at A) */
    /* RDX = u1 running pointer */
    /* RCX = v1 base */
    /* R8  = u2 running pointer */
    /* R9  = v2 base */
    xorq    %rbx, %rbx             /* i = 0 */

.L_phase1_outer:
    cmpq    %r14, %rbx
    jge     .L_phase1_done

    /* Broadcast u1[i] and u2[i] to YMM registers */
    vmovsd  (%rdx), %xmm0          /* load u1[i] */
    vbroadcastsd %xmm0, %ymm0      /* YMM0 = u1_i */
    vmovsd  (%r8), %xmm1           /* load u2[i] */
    vbroadcastsd %xmm1, %ymm1      /* YMM1 = u2_i */

    /* Vectorized inner loop (4 doubles per iteration) */
    movq    %r14, %rbp
    shrq    $2, %rbp               /* RBP = n / 4 */
    testq   %rbp, %rbp
    jz      .L_phase1_scalar_entry

    xorq    %rax, %rax             /* byte offset = 0 */
.L_phase1_vec:
    vmovupd (%rcx,%rax), %ymm2     /* load v1[j..j+3] */
    vmovupd (%r9,%rax), %ymm3      /* load v2[j..j+3] */

    vmulpd  %ymm2, %ymm0, %ymm2    /* u1_i * v1 */
    vmulpd  %ymm3, %ymm1, %ymm3    /* u2_i * v2 */
    vaddpd  %ymm3, %ymm2, %ymm2    /* YMM2 = update */

    vmovupd (%rdi,%rax), %ymm3     /* load A[i,j..j+3] */
    vaddpd  %ymm2, %ymm3, %ymm3    /* A += update */
    vmovupd %ymm3, (%rdi,%rax)     /* store */

    addq    $32, %rax              /* advance by 4 doubles = 32 bytes */
    decq    %rbp
    jnz     .L_phase1_vec

.L_phase1_scalar_entry:
    /* Remainder loop for n % 4 elements */
    movq    %r14, %rbp
    andq    $3, %rbp               /* RBP = n % 4 */
    testq   %rbp, %rbp
    jz      .L_phase1_next_row

.L_phase1_scalar:
    vmovsd  (%rcx,%rax), %xmm2     /* v1[j] */
    vmovsd  (%r9,%rax), %xmm3      /* v2[j] */
    vmulsd  %xmm0, %xmm2, %xmm2    /* u1_i * v1[j] */
    vmulsd  %xmm1, %xmm3, %xmm3    /* u2_i * v2[j] */
    vaddsd  %xmm3, %xmm2, %xmm2    /* update */
    vmovsd  (%rdi,%rax), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%rax)
    addq    $8, %rax
    decq    %rbp
    jnz     .L_phase1_scalar

.L_phase1_next_row:
    addq    %r15, %rdi             /* next row of A */
    addq    $8, %rdx               /* u1++ */
    addq    $8, %r8                /* u2++ */
    incq    %rbx
    jmp     .L_phase1_outer

.L_phase1_done:

    /* =============================================================
     * Phase 2: x += beta * A^T * y
     *   for j = 0..n-1:
     *       factor = beta * y[j]
     *       for i = 0..n-1:
     *           x[i] += factor * A[j,i]
     * =========================================================== */
    movq    %rsi, %rdi             /* RDI = row pointer for A (row j) */
    xorq    %rbx, %rbx             /* j = 0 */

    /* Load beta from stack */
    vmovsd  8(%rsp), %xmm1         /* XMM1 = beta */

.L_phase2_outer:
    cmpq    %r14, %rbx
    jge     .L_phase2_done

    /* factor = beta * y[j] */
    vmovsd  (%r12,%rbx,8), %xmm2   /* load y[j] */
    vmulsd  %xmm1, %xmm2, %xmm2    /* XMM2 = beta * y[j] */
    vbroadcastsd %xmm2, %ymm1      /* YMM1 = factor */

    /* Vectorized inner loop over i */
    movq    %r14, %rbp
    shrq    $2, %rbp               /* n / 4 */
    testq   %rbp, %rbp
    jz      .L_phase2_scalar_entry

    xorq    %rax, %rax             /* byte offset */
.L_phase2_vec:
    vmovupd (%rdi,%rax), %ymm2     /* load A[j,i..i+3] */
    vmovupd (%r11,%rax), %ymm3     /* load x[i..i+3] */
    vmulpd  %ymm2, %ymm1, %ymm2    /* factor * A */
    vaddpd  %ymm2, %ymm3, %ymm3    /* x += ... */
    vmovupd %ymm3, (%r11,%rax)     /* store x */
    addq    $32, %rax
    decq    %rbp
    jnz     .L_phase2_vec

.L_phase2_scalar_entry:
    movq    %r14, %rbp
    andq    $3, %rbp               /* n % 4 */
    testq   %rbp, %rbp
    jz      .L_phase2_next_row

.L_phase2_scalar:
    vmovsd  (%rdi,%rax), %xmm2     /* A[j,i] */
    vmovsd  (%r11,%rax), %xmm3     /* x[i] */
    vmulsd  %xmm2, %xmm1, %xmm2    /* factor * A (factor in XMM1 low) */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax)
    addq    $8, %rax
    decq    %rbp
    jnz     .L_phase2_scalar

.L_phase2_next_row:
    addq    %r15, %rdi             /* next row of A */
    incq    %rbx
    jmp     .L_phase2_outer

.L_phase2_done:

    /* =============================================================
     * Phase 3: x += z
     * =========================================================== */
    movq    %r14, %rbp
    shrq    $2, %rbp               /* n / 4 */
    testq   %rbp, %rbp
    jz      .L_phase3_scalar_entry

    xorq    %rax, %rax
.L_phase3_vec:
    vmovupd (%r11,%rax), %ymm2     /* load x */
    vmovupd (%r13,%rax), %ymm3     /* load z */
    vaddpd  %ymm3, %ymm2, %ymm2    /* x + z */
    vmovupd %ymm2, (%r11,%rax)     /* store x */
    addq    $32, %rax
    decq    %rbp
    jnz     .L_phase3_vec

.L_phase3_scalar_entry:
    movq    %r14, %rbp
    andq    $3, %rbp               /* n % 4 */
    testq   %rbp, %rbp
    jz      .L_phase3_done

.L_phase3_scalar:
    vmovsd  (%r11,%rax), %xmm2
    vmovsd  (%r13,%rax), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax)
    addq    $8, %rax
    decq    %rbp
    jnz     .L_phase3_scalar

.L_phase3_done:

    /* =============================================================
     * Phase 4: w += alpha * A * x
     *   for i = 0..n-1:
     *       sum = 0
     *       for j = 0..n-1:
     *           sum += A[i,j] * x[j]
     *       w[i] += alpha * sum
     * =========================================================== */
    /* Load alpha from stack */
    vmovsd  (%rsp), %xmm0          /* XMM0 = alpha */
    vbroadcastsd %xmm0, %ymm0      /* YMM0 = alpha (broadcast) */

    movq    %rsi, %rdi             /* RDI = row pointer for A (row i) */
    xorq    %rbx, %rbx             /* i = 0 */

.L_phase4_outer:
    cmpq    %r14, %rbx
    jge     .L_phase4_done

    vxorpd  %ymm1, %ymm1, %ymm1    /* YMM1 = vector accumulator */
    vxorpd  %xmm2, %xmm2, %xmm2    /* XMM2 = scalar remainder accumulator */

    /* Vectorized inner loop */
    movq    %r14, %rbp
    shrq    $2, %rbp               /* n / 4 */
    testq   %rbp, %rbp
    jz      .L_phase4_scalar_entry

    xorq    %rax, %rax
.L_phase4_vec:
    vmovupd (%rdi,%rax), %ymm2     /* A[i, j..j+3] */
    vmovupd (%r11,%rax), %ymm3     /* x[j..j+3] */
    vmulpd  %ymm3, %ymm2, %ymm2    /* A * x */
    vaddpd  %ymm2, %ymm1, %ymm1    /* accumulate */
    addq    $32, %rax
    decq    %rbp
    jnz     .L_phase4_vec

.L_phase4_scalar_entry:
    movq    %r14, %rbp
    andq    $3, %rbp               /* n % 4 */
    testq   %rbp, %rbp
    jz      .L_phase4_reduce

.L_phase4_scalar:
    vmovsd  (%rdi,%rax), %xmm3     /* A[i,j] */
    vmovsd  (%r11,%rax), %xmm4     /* x[j] */
    vmulsd  %xmm4, %xmm3, %xmm3    /* A * x */
    vaddsd  %xmm3, %xmm2, %xmm2    /* scalar accumulate */
    addq    $8, %rax
    decq    %rbp
    jnz     .L_phase4_scalar

.L_phase4_reduce:
    /* Horizontal sum of YMM1 (4 doubles) -> XMM1[0] */
    vextractf128 $1, %ymm1, %xmm3  /* high 128 bits */
    vaddpd  %xmm3, %xmm1, %xmm1    /* add high to low */
    vhaddpd %xmm1, %xmm1, %xmm1    /* hadd: [a+b, c+d] -> [a+b+c+d, ...] */
    vaddsd  %xmm2, %xmm1, %xmm1    /* add scalar remainder */

    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm1, %xmm1    /* alpha * sum */

    /* w[i] += alpha*sum */
    vmovsd  (%r10,%rbx,8), %xmm2   /* load w[i] */
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rbx,8)   /* store w[i] */

    /* Next row */
    addq    %r15, %rdi
    incq    %rbx
    jmp     .L_phase4_outer

.L_phase4_done:

    /* -------------------------------------------------------------
     * Epilogue: restore stack and callee-saved registers
     * ----------------------------------------------------------- */
    addq    $16, %rsp              /* remove alpha/beta spill slots */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
