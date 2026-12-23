.globl bicg
.type bicg, @function
bicg:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments */
    movq    %rdi, %r12        /* m */
    movq    %rsi, %r13        /* n */
    movq    %rdx, %r14        /* A */
    movq    %rcx, %r15        /* s */
    movq    %r8,  %r11        /* q */
    /* r9 = p (keep in r9) */
    movq    48(%rsp), %r10    /* r (7th argument, after 5 pushes) */

    /* Precompute m*8 (bytes per row) */
    movq    %r12, %rax
    shlq    $3, %rax          /* rax = m * 8 */

    /* ------------------------------------------------------------------ */
    /* Zero s (length m) */
    /* ------------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rdi        /* current s pointer */
    movq    %r12, %rbx
    shrq    $2, %rbx          /* number of 4-double chunks */
    testq   %rbx, %rbx
    jz      .zero_s_rem
.zero_s_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rbx
    jnz     .zero_s_vec
.zero_s_rem:
    movq    %r12, %rbx
    andq    $3, %rbx          /* remainder elements */
    testq   %rbx, %rbx
    jz      .zero_s_done
.zero_s_scalar:
    vmovq   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rbx
    jnz     .zero_s_scalar
.zero_s_done:

    /* ------------------------------------------------------------------ */
    /* Compute s = A^T * r */
    /* ------------------------------------------------------------------ */
    xorq    %rsi, %rsi        /* i = 0 */
    movq    %r14, %rdx        /* row pointer = A */
.outer_s:
    /* Broadcast r[i] */
    vmovsd  (%r10,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Inner loop over j */
    movq    %r15, %rdi        /* s base */
    xorq    %rcx, %rcx        /* j = 0 */
    movq    %r12, %rbx
    shrq    $2, %rbx
    testq   %rbx, %rbx
    jz      .inner_s_rem
.inner_s_vec:
    vmovupd (%rdx,%rcx,8), %ymm2          /* A[i*m + j] */
    vmovupd (%rdi,%rcx,8), %ymm3          /* s[j] */
    vfmadd231pd %ymm1, %ymm2, %ymm3       /* s[j] += A[i*m + j] * r[i] */
    vmovupd %ymm3, (%rdi,%rcx,8)          /* store s[j] */
    addq    $4, %rcx
    decq    %rbx
    jnz     .inner_s_vec
.inner_s_rem:
    movq    %r12, %rbx
    andq    $3, %rbx
    testq   %rbx, %rbx
    jz      .inner_s_done
    movq    %rcx, %r8
.inner_s_scalar:
    vmovsd  (%rdx,%r8,8), %xmm2
    vmovsd  (%rdi,%r8,8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%r8,8)
    incq    %r8
    decq    %rbx
    jnz     .inner_s_scalar
.inner_s_done:

    /* Next row */
    addq    %rax, %rdx        /* row pointer += m*8 */
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .outer_s

    /* ------------------------------------------------------------------ */
    /* Compute q = A * p */
    /* ------------------------------------------------------------------ */
    xorq    %rsi, %rsi        /* i = 0 */
    movq    %r14, %rdx        /* row pointer = A */
.outer_q:
    vxorpd  %ymm0, %ymm0, %ymm0    /* accumulator = 0 */

    /* Vectorized inner loop */
    xorq    %rcx, %rcx
    movq    %r12, %rbx
    shrq    $2, %rbx
    testq   %rbx, %rbx
    jz      .inner_q_rem
.inner_q_vec:
    vmovupd (%rdx,%rcx,8), %ymm2          /* A[i*m + j] */
    vmovupd (%r9,%rcx,8), %ymm3           /* p[j] */
    vfmadd231pd %ymm2, %ymm3, %ymm0       /* acc += A * p */
    addq    $4, %rcx
    decq    %rbx
    jnz     .inner_q_vec
.inner_q_rem:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0           /* sum in low 64 bits */

    /* Scalar remainder */
    movq    %r12, %rbx
    andq    $3, %rbx
    testq   %rbx, %rbx
    jz      .store_q
    movq    %rcx, %r8
.inner_q_scalar:
    vmovsd  (%rdx,%r8,8), %xmm2
    vmovsd  (%r9,%r8,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r8
    decq    %rbx
    jnz     .inner_q_scalar

.store_q:
    vmovsd  %xmm0, (%r11,%rsi,8)          /* q[i] = sum */

    /* Next row */
    addq    %rax, %rdx
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .outer_q

    /* ------------------------------------------------------------------ */
    /* Epilogue */
    /* ------------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size bicg, .-bicg
