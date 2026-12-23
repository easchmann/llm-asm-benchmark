/* mvt: x1 += A*y1 ; x2 += A^T*y2 */
    .text
    .globl mvt
mvt:
    /* Save callee-saved registers. */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Preserve arguments in callee-saved registers. */
    movq    %rdi, %r15          /* n      */
    movq    %rsi, %r13          /* x1     */
    movq    %rdx, %r14          /* x2     */
    movq    %rcx, %rbx          /* y1     */
    movq    %r8,  %r12          /* y2     */
    movq    %r9,  %rbp          /* A      */

    /* row stride in bytes: 8 * n */
    movq    %r15, %r11
    shlq    $3, %r11

    /* ---------- Pass 1: x1 += A * y1 ---------- */
    xorq    %r8, %r8            /* i = 0 */
.L1_outer_i:
    cmpq    %r15, %r8
    jge     .L1_outer_done

    /* zero vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* row base: &A[i*n] */
    movq    %rbp, %r10
    movq    %r8, %rax
    imulq   %r11, %rax
    addq    %rax, %r10

    /* j = 0 */
    xorq    %rdx, %rdx

    /* number of elements to process in 4‑double chunks */
    movq    %r15, %rax
    andq    $-4, %rax

    cmpq    %rax, %rdx
    jge     .L1_vec_done

.L1_vec_loop:
    vmovupd (%r10,%rdx,8), %ymm1   /* A[i*n+j .. j+3] */
    vmovupd (%rbx,%rdx,8), %ymm2   /* y1[j..j+3]       */
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L1_vec_loop

.L1_vec_done:
    /* horizontal sum: ymm0 -> xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* scalar tail */
    cmpq    %r15, %rdx
    jge     .L1_scalar_done
.L1_scalar_loop:
    movsd   (%r10,%rdx,8), %xmm1
    movsd   (%rbx,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %rdx
    cmpq    %r15, %rdx
    jl      .L1_scalar_loop
.L1_scalar_done:

    /* x1[i] += sum */
    movsd   (%r13,%r8,8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r13,%r8,8)

    incq    %r8
    jmp     .L1_outer_i
.L1_outer_done:

    /* ---------- Pass 2: x2 += A^T * y2 ---------- */
    xorq    %rcx, %rcx           /* j = 0 */
.L2_outer_j:
    cmpq    %r15, %rcx
    jge     .L2_outer_done

    /* broadcast y2[j] into ymm0 */
    vbroadcastsd (%r12,%rcx,8), %ymm0

    /* row base of A: &A[j*n] */
    movq    %rbp, %r9
    movq    %rcx, %rax
    imulq   %r11, %rax
    addq    %rax, %r9

    /* i = 0 */
    xorq    %rdx, %rdx

    /* vector loop count */
    movq    %r15, %rax
    andq    $-4, %rax

    cmpq    %rax, %rdx
    jge     .L2_vec_done

.L2_vec_loop:
    vmovupd (%r9,%rdx,8), %ymm1   /* A[j*n+i .. i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1   /* y2[j] * row */
    vmovupd (%r14,%rdx,8), %ymm2   /* x2[i..i+3] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rdx,8)
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jl      .L2_vec_loop

.L2_vec_done:
    /* scalar tail */
    cmpq    %r15, %rdx
    jge     .L2_scalar_done
.L2_scalar_loop:
    movsd   (%r9,%rdx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r14,%rdx,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14,%rdx,8)
    addq    $1, %rdx
    cmpq    %r15, %rdx
    jl      .L2_scalar_loop
.L2_scalar_done:

    incq    %rcx
    jmp     .L2_outer_j
.L2_outer_done:

    /* clear upper parts of YMM registers for performance */
    vzeroupper

    /* restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
