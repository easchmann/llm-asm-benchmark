.text
.globl gemver
.type gemver, @function
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move register arguments to callee-saved registers */
    movq    %rdi, %r13            /* n */
    movq    %rsi, %r12            /* A */

    /* Load stack arguments (w, x, y, z) after the 6 pushes.
     * Stack layout after pushes (rsp -> top):
     *   0(%rsp)     : saved r15
     *   8(%rsp)     : saved r14
     *   16(%rsp)    : saved r13
     *   24(%rsp)    : saved r12
     *   32(%rsp)    : saved rbx
     *   40(%rsp)    : saved rbp
     *   48(%rsp)    : return address
     *   56(%rsp)    : w (9th arg)
     *   64(%rsp)    : x (10th arg)
     *   72(%rsp)    : y (11th arg)
     *   80(%rsp)    : z (12th arg) */
    movq    56(%rsp), %rbx        /* w */
    movq    64(%rsp), %rbp        /* x */
    movq    72(%rsp), %r14        /* y */
    movq    80(%rsp), %r15        /* z */

    /* Allocate space for alpha and beta on stack */
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)         /* alpha */
    movsd   %xmm1, 8(%rsp)        /* beta */

    /* Compute row_stride = n * 8 */
    movq    %r13, %r10
    salq    $3, %r10              /* %r10 = n * 8 */

    /* ------------------------------------------------------------------
     * Loop 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ------------------------------------------------------------------ */
    movq    %r12, %rsi            /* row pointer = A */
    xorq    %rdi, %rdi            /* i = 0 */
.loop1_i:
    vbroadcastsd (%rdx, %rdi, 8), %ymm0   /* u1[i] */
    vbroadcastsd (%r8, %rdi, 8), %ymm1    /* u2[i] */

    xorq    %rax, %rax            /* j = 0 */
    movq    %r13, %r11
    subq    $4, %r11
    jl      .loop1_i_scalar

.loop1_j_vec:
    vmovupd (%rcx, %rax, 8), %ymm2        /* v1[j:j+3] */
    vmovupd (%r9, %rax, 8), %ymm3         /* v2[j:j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rsi, %rax, 8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi, %rax, 8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jle     .loop1_j_vec

.loop1_i_scalar:
    cmpq    %r13, %rax
    jge     .loop1_i_end
.loop1_j_scalar:
    vmovsd  (%rcx, %rax, 8), %xmm2
    vmovsd  (%r9, %rax, 8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%rsi, %rax, 8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rax, 8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .loop1_j_scalar

.loop1_i_end:
    addq    %r10, %rsi            /* advance row pointer */
    addq    $1, %rdi
    cmpq    %r13, %rdi
    jl      .loop1_i

    /* ------------------------------------------------------------------
     * Loop 2: x[i] += beta * sum_j A[j*n + i] * y[j]
     *         (reordered: for each j, update all i)
     * ------------------------------------------------------------------ */
    vmovsd  8(%rsp), %xmm0        /* beta */
    xorq    %rdi, %rdi            /* j = 0 */
    movq    %r12, %r11            /* row pointer = A */
.loop2_j:
    vmovsd  (%r14, %rdi, 8), %xmm1        /* y[j] */
    vmulsd  %xmm0, %xmm1, %xmm1           /* beta * y[j] */
    vbroadcastsd %xmm1, %ymm1

    xorq    %rax, %rax            /* i = 0 */
    movq    %r13, %r8
    subq    $4, %r8
    jl      .loop2_j_scalar

.loop2_i_vec:
    vmovupd (%r11, %rax, 8), %ymm0        /* A[j*n + i] */
    vmovupd (%rbp, %rax, 8), %ymm2        /* x[i:i+3] */
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp, %rax, 8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jle     .loop2_i_vec

.loop2_j_scalar:
    cmpq    %r13, %rax
    jge     .loop2_j_end
.loop2_i_scalar:
    vmovsd  (%r11, %rax, 8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbp, %rax, 8), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %rax, 8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .loop2_i_scalar

.loop2_j_end:
    addq    %r10, %r11            /* next row */
    addq    $1, %rdi
    cmpq    %r13, %rdi
    jl      .loop2_j

    /* ------------------------------------------------------------------
     * Loop 3: x[i] += z[i]
     * ------------------------------------------------------------------ */
    xorq    %rax, %rax
    movq    %r13, %rdi
    subq    $4, %rdi
    jl      .loop3_scalar
.loop3_vec:
    vmovupd (%rbp, %rax, 8), %ymm0
    vmovupd (%r15, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp, %rax, 8)
    addq    $4, %rax
    cmpq    %rdi, %rax
    jle     .loop3_vec
.loop3_scalar:
    cmpq    %r13, %rax
    jge     .loop3_end
.loop3_scalar_loop:
    vmovsd  (%rbp, %rax, 8), %xmm0
    vmovsd  (%r15, %rax, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp, %rax, 8)
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .loop3_scalar_loop
.loop3_end:

    /* ------------------------------------------------------------------
     * Loop 4: w[i] += alpha * sum_j A[i*n + j] * x[j]
     * ------------------------------------------------------------------ */
    vbroadcastsd (%rsp), %ymm5            /* alpha */
    movq    %r12, %r11            /* row pointer = A */
    xorq    %rdi, %rdi            /* i = 0 */
.loop4_i:
    vxorpd  %ymm4, %ymm4, %ymm4   /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3   /* scalar accumulator */

    xorq    %rax, %rax            /* j = 0 */
    movq    %r13, %r8
    subq    $4, %r8
    jl      .loop4_i_scalar

.loop4_j_vec:
    vmovupd (%r11, %rax, 8), %ymm0        /* A[i*n + j] */
    vmovupd (%rbp, %rax, 8), %ymm1        /* x[j:j+3] */
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %r8, %rax
    jle     .loop4_j_vec

.loop4_i_scalar:
    cmpq    %r13, %rax
    jge     .loop4_i_hsum
.loop4_j_scalar:
    vmovsd  (%r11, %rax, 8), %xmm0
    vmovsd  (%rbp, %rax, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0           /* xmm5 = low 64 bits of ymm5 */
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .loop4_j_scalar

.loop4_i_hsum:
    /* Horizontal sum of ymm4 */
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4           /* add scalar remainder */

    /* w[i] += sum */
    vmovsd  (%rbx, %rdi, 8), %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %rdi, 8)

    addq    %r10, %r11            /* next row */
    addq    $1, %rdi
    cmpq    %r13, %rdi
    jl      .loop4_i

    /* Epilogue */
    addq    $16, %rsp             /* deallocate alpha/beta */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
