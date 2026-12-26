#include <x86intrin.h> /* for AVX2 intrinsics? Not needed, pure assembly */

.section .text
.balign 16
.globl gemver
.type gemver, @function

gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Set up frame pointer for stack arguments */
    movq    %rsp, %rbp

    /* Register assignment:
       %rbx = n
       %r12 = A
       %r13 = u1
       %r14 = v1
       %r15 = u2
       %r9  = v2
       %r10 = n*8 (row stride in bytes)
       %r11 = row_base (current row of A)
       %rax = loop index i (outer)
       %rcx = loop index j (inner) / temporary
       %r8  = limit (multiple of 4)
       %rdi = w (later)
       %rsi = x (later)
       %rdx = y (later)
       %rcx = z (later, then reused)
       YMM2 = alpha (broadcast)
       YMM3 = beta  (broadcast)
    */

    movq    %rdi, %rbx            /* n */
    movq    %rsi, %r12            /* A */
    movq    %rdx, %r13            /* u1 */
    movq    %rcx, %r14            /* v1 */
    movq    %r8,  %r15            /* u2 */
    movq    %r9,  %r9             /* v2 (already in r9) */

    /* Broadcast alpha and beta to YMM registers */
    vbroadcastsd %xmm0, %ymm2     /* alpha */
    vbroadcastsd %xmm1, %ymm3     /* beta */

    /* Precompute row stride in bytes: n*8 */
    leaq    (%rbx,%rbx,8), %r10   /* r10 = n*8? Wait: n*8 = n<<3. Better: leaq (%rbx,,%rbx,8) no. */
    /* Actually: n*8 = n << 3. Use leaq (%rbx,%rbx,8) is 9*rbx. Use shift: */
    movq    %rbx, %r10
    salq    $3, %r10              /* r10 = n * 8 */

    /* Load stack arguments: w, x, y, z */
    /* Stack layout after pushes:
       rbp+0: saved rbp
       rbp+8: return address
       rbp+16: w
       rbp+24: x
       rbp+32: y
       rbp+40: z
    */
    movq    16(%rbp), %rdi        /* w */
    movq    24(%rbp), %rsi        /* x */
    movq    32(%rbp), %rdx        /* y */
    movq    40(%rbp), %rcx        /* z */

    /* ================================================================
       Step 1: A = A + u1*v1^T + u2*v2^T
       Outer loop over i (rows), inner loop over j (columns) vectorized by 4.
       ================================================================ */
    movq    %r12, %r11            /* row_base = A */
    xorq    %rax, %rax            /* i = 0 */

    /* Compute vector loop limit (largest multiple of 4 <= n) */
    movq    %rbx, %r8
    andq    $-4, %r8              /* r8 = limit */

.loop_i_step1:
    cmpq    %rbx, %rax
    jge     .end_loop_i_step1

    /* Load u1[i] and u2[i], broadcast to YMM4, YMM5 */
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm5
    vbroadcastsd %xmm4, %ymm4
    vbroadcastsd %xmm5, %ymm5

    /* Inner loop over j */
    xorq    %rcx, %rcx            /* j = 0 */

.loop_j_step1_vec:
    cmpq    %r8, %rcx
    jge     .end_j_step1_vec

    vmovupd (%r14,%rcx,8), %ymm6      /* v1[j:j+3] */
    vmovupd (%r9,%rcx,8),  %ymm7      /* v2[j:j+3] */
    vmovupd (%r11,%rcx,8), %ymm8      /* A[i][j:j+3] */

    vmulpd  %ymm6, %ymm4, %ymm9       /* ymm9 = u1[i] * v1 */
    vfmadd231pd %ymm7, %ymm5, %ymm9   /* ymm9 += u2[i] * v2 */
    vaddpd  %ymm9, %ymm8, %ymm8       /* A += ... */
    vmovupd %ymm8, (%r11,%rcx,8)      /* store */

    addq    $4, %rcx
    jmp     .loop_j_step1_vec

.end_j_step1_vec:
    /* Scalar remainder for j */
    cmpq    %rbx, %rcx
    jge     .end_j_step1_scalar

.loop_j_step1_scalar:
    movsd   (%r14,%rcx,8), %xmm6      /* v1[j] */
    movsd   (%r9,%rcx,8),  %xmm7      /* v2[j] */
    movsd   (%r11,%rcx,8), %xmm8      /* A[i][j] */

    mulsd   %xmm4, %xmm6              /* u1[i] * v1[j] */
    mulsd   %xmm5, %xmm7              /* u2[i] * v2[j] */
    addsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm8
    movsd   %xmm8, (%r11,%rcx,8)

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .loop_j_step1_scalar

.end_j_step1_scalar:
    /* Next row */
    addq    %r10, %r11                /* row_base += n*8 */
    incq    %rax
    jmp     .loop_i_step1

.end_loop_i_step1:

    /* ================================================================
       Step 2: x = x + beta * A^T * y + z
       First: x += z (vectorized)
       Then: for each row j of A, x += beta * y[j] * A[j][:]
       ================================================================ */

    /* x += z */
    movq    %rbx, %r8
    andq    $-4, %r8                  /* limit */
    xorq    %r9, %r9                  /* i = 0 */

.loop_xz_vec:
    cmpq    %r8, %r9
    jge     .end_xz_vec
    vmovupd (%rsi,%r9,8), %ymm4       /* x */
    vmovupd (%rcx,%r9,8), %ymm5       /* z */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%r9,8)
    addq    $4, %r9
    jmp     .loop_xz_vec

.end_xz_vec:
    cmpq    %rbx, %r9
    jge     .end_xz_scalar

.loop_xz_scalar:
    movsd   (%rsi,%r9,8), %xmm4
    addsd   (%rcx,%r9,8), %xmm4
    movsd   %xmm4, (%rsi,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .loop_xz_scalar

.end_xz_scalar:

    /* Now compute beta * A^T * y and add to x */
    /* We'll iterate j (rows of A), and for each j update x[i] += beta * y[j] * A[j][i] */
    xorq    %r8, %r8                  /* j = 0 */
    movq    %r12, %r11                /* row_base = A */

.loop_j_step2:
    cmpq    %rbx, %r8
    jge     .end_loop_j_step2

    /* Load y[j], broadcast, multiply by beta */
    vmovsd  (%rdx,%r8,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4       /* ymm4 = beta * y[j] */

    /* Inner loop over i (columns) */
    movq    %rbx, %rax
    andq    $-4, %rax                 /* limit_i */
    xorq    %r9, %r9                  /* i = 0 */

.loop_i_step2_vec:
    cmpq    %rax, %r9
    jge     .end_i_step2_vec

    vmovupd (%r11,%r9,8), %ymm5       /* A[j][i:i+3] */
    vmulpd  %ymm4, %ymm5, %ymm5       /* beta * y[j] * A */
    vaddpd  (%rsi,%r9,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%r9,8)       /* x[i:i+3] += ... */

    addq    $4, %r9
    jmp     .loop_i_step2_vec

.end_i_step2_vec:
    cmpq    %rbx, %r9
    jge     .end_i_step2_scalar

.loop_i_step2_scalar:
    movsd   (%r11,%r9,8), %xmm5
    mulsd   %xmm4, %xmm5              /* xmm4 low = beta*y[j] */
    addsd   (%rsi,%r9,8), %xmm5
    movsd   %xmm5, (%rsi,%r9,8)
    incq    %r9
    cmpq    %rbx, %r9
    jl      .loop_i_step2_scalar

.end_i_step2_scalar:
    /* Next row */
    addq    %r10, %r11                /* row_base += n*8 */
    incq    %r8
    jmp     .loop_j_step2

.end_loop_j_step2:

    /* ================================================================
       Step 3: w = w + alpha * A * x
       For each row i: w[i] += alpha * sum_j A[i][j] * x[j]
       ================================================================ */

    xorq    %r8, %r8                  /* i = 0 */
    movq    %r12, %r11                /* row_base = A */

.loop_i_step3:
    cmpq    %rbx, %r8
    jge     .end_loop_i_step3

    /* Accumulator for dot product */
    vxorpd  %ymm4, %ymm4, %ymm4       /* zero */

    movq    %rbx, %rax
    andq    $-4, %rax                 /* limit_j */
    xorq    %r9, %r9                  /* j = 0 */

.loop_j_step3_vec:
    cmpq    %rax, %r9
    jge     .end_j_step3_vec

    vmovupd (%r11,%r9,8), %ymm5       /* A[i][j:j+3] */
    vmovupd (%rsi,%r9,8), %ymm6       /* x[j:j+3] */
    vfmadd231pd %ymm5, %ymm6, %ymm4   /* acc += A * x */

    addq    $4, %r9
    jmp     .loop_j_step3_vec

.end_j_step3_vec:
    /* Horizontal sum of ymm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4       /* xmm4[0] = sum of 4 elements */

    /* Scalar remainder for j */
    cmpq    %rbx, %r9
    jge     .end_j_step3_scalar

.loop_j_step3_scalar:
    movsd   (%r11,%r9,8), %xmm5
    mulsd   (%rsi,%r9,8), %xmm5
    addsd   %xmm5, %xmm4              /* accumulate into low 64 bits */
    incq    %r9
    cmpq    %rbx, %r9
    jl      .loop_j_step3_scalar

.end_j_step3_scalar:
    /* Multiply by alpha and add to w[i] */
    mulsd   %xmm2, %xmm4              /* alpha * sum (xmm2 low = alpha) */
    addsd   (%rdi,%r8,8), %xmm4       /* w[i] += ... */
    movsd   %xmm4, (%rdi,%r8,8)

    /* Next row */
    addq    %r10, %r11                /* row_base += n*8 */
    incq    %r8
    jmp     .loop_i_step3

.end_loop_i_step3:

    /* Epilogue: restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
