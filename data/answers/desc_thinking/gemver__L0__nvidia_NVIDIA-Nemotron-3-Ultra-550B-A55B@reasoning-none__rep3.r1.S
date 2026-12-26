#define VEC_WIDTH 4
#define VEC_SIZE (VEC_WIDTH * 8)

.macro VLOAD reg, mem
    vmovupd \mem, \reg
.endm

.macro VSTORE mem, reg
    vmovupd \reg, \mem
.endm

.macro VFMA dst, src1, src2
    vfmadd231pd \src2, \src1, \dst
.endm

.macro VFMA_LOAD dst, src1, mem
    vfmadd231pd \mem, \src1, \dst
.endm

.macro VBROADCAST reg, xmm
    vbroadcastsd \xmm, \reg
.endm

.macro VZERO reg
    vxorpd \reg, \reg, \reg
.endm

.macro VHADD reg
    vhaddpd \reg, \reg, \reg
.endm

.macro VPERM reg, imm
    vpermilpd $\imm, \reg, \reg
.endm

.macro VEXTRACT reg
    vextractf128 $0, \reg, \reg
.endm

.section .text
.balign 32
.type gemver,@function
.globl gemver
gemver:
    /* ============================================================
     * Register Allocation (Callee-saved: RBX, RBP, R12-R15)
     * ------------------------------------------------------------
     * R15 = n (loop bound)
     * R14 = A base address
     * R13 = u1 base
     * R12 = v1 base
     * RBX = u2 base
     * RBP = v2 base
     * ------------------------------------------------------------
     * Caller-saved used for temps/pointers:
     * RAX, RCX, RDX, RSI, RDI, R8, R9, R10, R11
     * XMM13 = alpha (broadcasted to YMM13)
     * XMM14 = beta  (broadcasted to YMM14)
     * YMM15 = temporary accumulator (dot products)
     * ============================================================ */

    /* Prologue */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load Arguments */
    movq    %rdi, %r15            /* R15 = n */
    movq    %rcx, %r14            /* R14 = A */
    movq    %r8,  %r13            /* R13 = u1 */
    movq    %r9,  %r12            /* R12 = v1 */

    /* Stack args: 48(%rsp)=u2, 56=v2, 64=w, 72=x, 80=y, 88=z (after 6 pushes) */
    movq    48(%rsp), %rbx        /* RBX = u2 */
    movq    56(%rsp), %rbp        /* RBP = v2 */
    movq    64(%rsp), %r8         /* R8  = w */
    movq    72(%rsp), %r9         /* R9  = x */
    movq    80(%rsp), %r10        /* R10 = y */
    movq    88(%rsp), %r11        /* R11 = z */

    /* Load alpha, beta (passed by value in RSI, RDX) */
    vmovq   %rsi, %xmm13          /* alpha */
    vmovq   %rdx, %xmm14          /* beta  */
    VBROADCAST %ymm13, %xmm13     /* YMM13 = alpha * 4 */
    VBROADCAST %ymm14, %xmm14     /* YMM14 = beta  * 4 */

    /* ------------------------------------------------------------
     * STEP 1: A = A + u1*v1^T + u2*v2^T
     * A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
     * Loop i (rows), inner loop j vectorized by 4.
     * ----------------------------------------------------------*/
    xorq    %rax, %rax            /* RAX = i = 0 */
    testq   %r15, %r15
    jz      step1_done

step1_outer:
    /* Broadcast u1[i], u2[i] */
    vmovsd  (%r13,%rax,8), %xmm0  /* u1[i] */
    vmovsd  (%rbx,%rax,8), %xmm1  /* u2[i] */
    VBROADCAST %ymm0, %xmm0       /* YMM0 = u1[i] */
    VBROADCAST %ymm1, %xmm1       /* YMM1 = u2[i] */

    movq    %r15, %rcx            /* RCX = n (inner counter) */
    leaq    (%r14,%rax,8), %rdx   /* RDX = &A[i*n] (row start) */
    shrq    $2, %rcx
    jz      step1_scalar

step1_vec:
    VLOAD   %ymm2, (%r12)         /* v1[j] */
    VLOAD   %ymm3, (%rbp)         /* v2[j] */
    VLOAD   %ymm4, (%rdx)         /* A[i*n+j] */

    VFMA    %ymm4, %ymm0, %ymm2   /* A += u1[i]*v1 */
    VFMA    %ymm4, %ymm1, %ymm3   /* A += u2[i]*v2 */

    VSTORE  (%rdx), %ymm4

    addq    $VEC_SIZE, %r12
    addq    $VEC_SIZE, %rbp
    addq    $VEC_SIZE, %rdx
    decq    %rcx
    jnz     step1_vec

step1_scalar:
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      step1_next_row

step1_scalar_loop:
    vmovsd  (%r12), %xmm2         /* v1[j] */
    vmovsd  (%rbp), %xmm3         /* v2[j] */
    vmovsd  (%rdx), %xmm4         /* A[i*n+j] */

    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx)

    addq    $8, %r12
    addq    $8, %rbp
    addq    $8, %rdx
    decq    %rcx
    jnz     step1_scalar_loop

step1_next_row:
    /* Restore v1, v2 bases for next row */
    movq    56(%rsp), %r12        /* Reload v1 base (R12) */
    movq    48(%rsp), %rbp        /* Reload v2 base (RBP) -- wait, u2 is RBX, v2 is RBP */
    /* Actually R12=v1, RBP=v2, RBX=u2, R13=u1. These are constant bases. */
    /* We modified R12, RBP, RBX? No, RBX/R13 not modified in inner loop. R12/RBP modified. */
    /* We must reload R12 (v1) and RBP (v2) from saved registers or stack. */
    /* R12 is callee-saved, holds v1 base. We clobbered it. Must restore. */
    /* RBP is callee-saved, holds v2 base. We clobbered it. Must restore. */
    /* But we pushed R12, RBP at start. They are on stack. */
    /* Stack: 0=rbp, 8=rbx, 16=r12, 24=r13, 32=r14, 40=r15. */
    /* Original R12 (v1) at 16(%rsp). Original RBP (v2) at 0(%rsp). */
    movq    16(%rsp), %r12        /* Restore v1 base */
    movq    0(%rsp),  %rbp        /* Restore v2 base */
    /* RBX (u2) and R13 (u1) were not touched in inner loop. */

    incq    %rax
    cmpq    %r15, %rax
    jne     step1_outer

step1_done:
    /* Restore v1, v2 bases permanently for Step 2/4 */
    movq    16(%rsp), %r12        /* v1 */
    movq    0(%rsp),  %rbp        /* v2 */

    /* ------------------------------------------------------------
     * STEP 2: x = x + beta * A^T * y
     * x[i] += beta * sum_j (A[j*n + i] * y[j])
     * Access A column-wise (stride n*8). Vectorize outer loop i by 4.
     * Inner loop j scalar (strided load) or vectorized via transpose? 
     * Since A is row-major, A[j*n+i] is strided. Best: Vectorize i (output).
     * Load y[j] broadcast, load A[j*n + i:i+3] (contiguous), FMA into x[i:i+3].
     * ----------------------------------------------------------*/
    xorq    %rax, %rax            /* RAX = i (outer, step 4) */
    testq   %r15, %r15
    jz      step2_done

    /* Pre-load x base (R9) and y base (R10) */
    /* R9 = x, R10 = y, R14 = A, R15 = n, YMM14 = beta */

step2_outer:
    /* Process 4 elements of x at a time: i, i+1, i+2, i+3 */
    movq    %r15, %rcx            /* RCX = n (inner loop j) */
    leaq    (%r9,%rax,8), %rdx    /* RDX = &x[i] */
    leaq    (%r14,%rax,8), %rsi   /* RSI = &A[0*n + i] (column start) */
    
    VZERO   %ymm15                /* Accumulator for 4 x elements */

    testq   %rcx, %rcx
    jz      step2_store

step2_inner:
    /* Load y[j] */
    vmovsd  (%r10), %xmm0         /* y[j] */
    VBROADCAST %ymm0, %xmm0       /* YMM0 = y[j] * 4 */

    /* Load A[j*n + i : i+3] (4 contiguous doubles) */
    VLOAD   %ymm1, (%rsi)         /* A_col[i:i+3] */

    /* Accumulate: ymm15 += y[j] * A_col */
    VFMA    %ymm15, %ymm0, %ymm1  /* ymm15 += y[j] * A_col */

    addq    $8, %r10              /* y++ */
    addq    %r15, %rsi            /* rsi += n*8 (next row same column block) */
    decq    %rcx
    jnz     step2_inner

    /* Horizontal sum not needed! We accumulated 4 separate dot products in YMM15 lanes. */
    /* Multiply by beta */
    VMUL_YMM %ymm15, %ymm14       /* ymm15 *= beta */

    /* Load current x[i:i+3] and add */
    VLOAD   %ymm0, (%rdx)         /* x[i:i+3] */
    VADD_YMM %ymm15, %ymm0        /* x += beta*A^T*y */
    VSTORE  (%rdx), %ymm0         /* store x[i:i+3] */

step2_store:
    addq    $VEC_WIDTH, %rax
    cmpq    %r15, %rax
    jb      step2_outer

    /* Handle remainder (n % 4) */
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      step2_done

step2_scalar_outer:
    movq    %r15, %rdx            /* RDX = n (inner) */
    leaq    (%r9,%rax,8), %rsi    /* RSI = &x[i] */
    leaq    (%r14,%rax,8), %rdi   /* RDI = &A[0*n+i] */
    vmovsd  (%rsi), %xmm15        /* acc = x[i] */

    testq   %rdx, %rdx
    jz      step2_scalar_store

step2_scalar_inner:
    vmovsd  (%r10), %xmm0         /* y[j] */
    vmovsd  (%rdi), %xmm1         /* A[j*n+i] */
    vmulsd  %xmm0, %xmm1, %xmm1   /* y[j] * A */
    vaddsd  %xmm1, %xmm15, %xmm15 /* acc += */

    addq    $8, %r10
    addq    %r15, %rdi            /* next row */
    decq    %rdx
    jnz     step2_scalar_inner

    vmulsd  %xmm14, %xmm15, %xmm15 /* * beta */
    vaddsd  (%rsi), %xmm15, %xmm15 /* + x[i] */
    vmovsd  %xmm15, (%rsi)         /* store */

    incq    %rax
    decq    %rcx
    jnz     step2_scalar_outer

step2_done:
    /* Restore y base (R10) - we destroyed it in inner loop */
    movq    80(%rsp), %r10        /* Reload y base from stack */

    /* ------------------------------------------------------------
     * STEP 3: x = x + z
     * ----------------------------------------------------------*/
    movq    %r15, %rcx            /* n */
    movq    %r9,  %rsi            /* x base */
    movq    %r11, %rdi            /* z base */
    shrq    $2, %rcx
    jz      step3_scalar

step3_vec:
    VLOAD   %ymm0, (%rsi)
    VLOAD   %ymm1, (%rdi)
    VADD_YMM %ymm1, %ymm0
    VSTORE  (%rsi), %ymm0
    addq    $VEC_SIZE, %rsi
    addq    $VEC_SIZE, %rdi
    decq    %rcx
    jnz     step3_vec

step3_scalar:
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      step3_done

step3_scalar_loop:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vaddsd  %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     step3_scalar_loop

step3_done:
    /* ------------------------------------------------------------
     * STEP 4: w = w + alpha * A * x
     * w[i] += alpha * sum_j (A[i*n + j] * x[j])
     * Vectorize i (outer) by 4. Inner j vectorized by 4.
     * ----------------------------------------------------------*/
    xorq    %rax, %rax            /* i = 0 */
    testq   %r15, %r15
    jz      step4_done

    /* R8 = w base, R9 = x base (updated), R14 = A base, R15 = n, YMM13 = alpha */

step4_outer:
    /* Process 4 rows at once: i, i+1, i+2, i+3 */
    /* Accumulators for 4 rows */
    VZERO   %ymm0
    VZERO   %ymm1
    VZERO   %ymm2
    VZERO   %ymm3

    movq    %r15, %rcx            /* RCX = n (inner j) */
    leaq    (%r14,%rax,8), %rdx   /* RDX = &A[i*n] (row i) */
    leaq    (%rdx,%r15,8), %rsi   /* RSI = &A[(i+1)*n] */
    leaq    (%rsi,%r15,8), %rdi   /* RDI = &A[(i+2)*n] */
    leaq    (%rdi,%r15,8), %r8    /* R8  = &A[(i+3)*n] -- clobbers w base! Save w base. */
    /* Save w base in R11 (z base, done with z) */
    movq    %r8, %r11             /* R11 = &A[(i+3)*n] */
    movq    64(%rsp), %r8         /* Reload w base into R8 */

    testq   %rcx, %rcx
    jz      step4_horizontal

    /* Vectorized inner loop j by 4 */
    shrq    $2, %rcx
    jz      step4_scalar_inner

step4_vec_inner:
    /* Load x[j:j+3] */
    VLOAD   %ymm4, (%r9)          /* x[j] */
    VLOAD   %ymm5, (%r9)          /* Not needed, just load once? No, vload loads 4. */
    /* We need x[j] for all 4 rows. Broadcast not needed, just multiply. */
    /* Load A rows */
    VLOAD   %ymm6, (%rdx)         /* Row i */
    VLOAD   %ymm7, (%rsi)         /* Row i+1 */
    VLOAD   %ymm8, (%rdi)         /* Row i+2 */
    VLOAD   %ymm9, (%r11)         /* Row i+3 */

    VFMA    %ymm0, %ymm4, %ymm6   /* acc0 += x * A_i */
    VFMA    %ymm1, %ymm4, %ymm7   /* acc1 += x * A_i+1 */
    VFMA    %ymm2, %ymm4, %ymm8   /* acc2 += x * A_i+2 */
    VFMA    %ymm3, %ymm4, %ymm9   /* acc3 += x * A_i+3 */

    addq    $VEC_SIZE, %r9        /* x += 4 */
    addq    $VEC_SIZE, %rdx
    addq    $VEC_SIZE, %rsi
    addq    $VEC_SIZE, %rdi
    addq    $VEC_SIZE, %r11
    decq    %rcx
    jnz     step4_vec_inner

step4_scalar_inner:
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      step4_horizontal

step4_scalar_inner_loop:
    vmovsd  (%r9), %xmm4          /* x[j] */
    VBROADCAST %ymm4, %xmm4       /* Broadcast for scalar FMA? No, use sd. */
    
    vmovsd  (%rdx), %xmm5         /* A[i,j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0   /* acc0 (low lane) */

    vmovsd  (%rsi), %xmm5         /* A[i+1,j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    vmovsd  (%rdi), %xmm5         /* A[i+2,j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%r11), %xmm5         /* A[i+3,j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    addq    $8, %r9
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r11
    decq    %rcx
    jnz     step4_scalar_inner_loop

step4_horizontal:
    /* Multiply accumulators by alpha */
    VMUL_YMM %ymm0, %ymm13
    VMUL_YMM %ymm1, %ymm13
    VMUL_YMM %ymm2, %ymm13
    VMUL_YMM %ymm3, %ymm13

    /* Load w[i:i+3] for 4 rows */
    /* w base in R8. Rows are contiguous in w? w is vector. w[i], w[i+1]... */
    leaq    (%r8,%rax,8), %rdx    /* &w[i] */
    
    /* We have 4 YMM accumulators (ymm0-ymm3). Each holds 4 partial sums for ONE row. */
    /* We need to horizontal sum each YMM to a scalar, then store to w[i], w[i+1]... */
    /* Or: Transpose? No, just hadd. */
    VHADD   %ymm0
    VHADD   %ymm1
    VHADD   %ymm2
    VHADD   %ymm3
    VPERM   %ymm0, 1              /* Permute to get sums in low 2 lanes */
    VPERM   %ymm1, 1
    VPERM   %ymm2, 1
    VPERM   %ymm3, 1
    VEXTRACT %ymm0                /* Low 128 in xmm0 */
    VEXTRACT %ymm1
    VEXTRACT %ymm2
    VEXTRACT %ymm3
    HADD_XMM %xmm0                /* Sum low 2 */
    HADD_XMM %xmm1
    HADD_XMM %xmm2
    HADD_XMM %xmm3

    /* Now xmm0[0] = sum row i, xmm1[0] = sum row i+1, etc. */
    /* Load w[i], w[i+1], w[i+2], w[i+3] */
    vmovsd  (%rdx), %xmm4         /* w[i] */
    vmovsd  8(%rdx), %xmm5        /* w[i+1] */
    vmovsd  16(%rdx), %xmm6       /* w[i+2] */
    vmovsd  24(%rdx), %xmm7       /* w[i+3] */

    vaddsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm3, %xmm7, %xmm7

    vmovsd  %xmm4, (%rdx)
    vmovsd  %xmm5, 8(%rdx)
    vmovsd  %xmm6, 16(%rdx)
    vmovsd  %xmm7, 24(%rdx)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      step4_outer

    /* Remainder rows (n % 4) */
    movq    %r15, %rcx
    andq    $3, %rcx
    jz      step4_done

step4_scalar_outer:
    /* Single row version */
    VZERO   %ymm0
    movq    %r15, %rdx
    leaq    (%r14,%rax,8), %rsi   /* A row */
    leaq    (%r8,%rax,8), %rdi    /* w[i] */
    shrq    $2, %rdx
    jz      step4_scalar_hadd

step4_scalar_vec_inner:
    VLOAD   %ymm1, (%r9)          /* x */
    VLOAD   %ymm2, (%rsi)         /* A */
    VFMA    %ymm0, %ymm1, %ymm2
    addq    $VEC_SIZE, %r9
    addq    $VEC_SIZE, %rsi
    decq    %rdx
    jnz     step4_scalar_vec_inner

    movq    %r15, %rdx
    andq    $3, %rdx
    jz      step4_scalar_hadd

step4_scalar_scalar_inner:
    vmovsd  (%r9), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r9
    addq    $8, %rsi
    decq    %rdx
    jnz     step4_scalar_scalar_inner

step4_scalar_hadd:
    VMUL_YMM %ymm0, %ymm13
    VHADD   %ymm0
    VPERM   %ymm0, 1
    VEXTRACT %ymm0
    HADD_XMM %xmm0
    vmovsd  (%rdi), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

    incq    %rax
    decq    %rcx
    jnz     step4_scalar_outer

step4_done:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
