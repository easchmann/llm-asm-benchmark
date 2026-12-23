/*  atax.S  --  y = A^T (A x)   with tmp = A x
 *  GNU assembler, AT&T syntax, x86-64 System V ABI
 *  Uses AVX2 / FMA instructions.  No AVX-512.
 */

.text
.globl  atax
.type   atax,@function
.align  32

atax:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers (6 pushes → 48 bytes,
     *            keeps stack 16-byte aligned)
     * ---------------------------------------------------------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument register mapping (System V AMD64 ABI)
     *   RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
     * ---------------------------------------------------------- */
    movq    %rdx, %rbx        /* RBX = A base (preserved)          */
    movq    %r9,  %r12        /* R12 = tmp base (preserved)        */
    movq    %rdi, %r13        /* R13 = m (preserved for phase 2)   */
    movq    %rdi, %r15        /* R15 = m copy for phase 1 counter  */

    /* n_vec = n & ~3  (multiple of 4) */
    movq    %rsi, %r14
    andq    $-4, %r14         /* R14 = n_vec */

    /* Precompute end pointer for phase-1 vector loop: x_base + n_vec*8 */
    leaq    (%rcx,%r14,8), %rdx   /* RDX = end_ptr_x */

    /* ------------------------------------------------------------
     * Phase 1: tmp = A * x
     *   Outer loop over rows (m iterations), counter in R15
     *   row_ptr in R11, tmp_ptr in R9, x_ptr in RDI
     * ---------------------------------------------------------- */
    movq    %rbx, %r11        /* row_ptr = A base */
    movq    %r12, %r9         /* tmp_ptr = tmp base */

.phase1_outer:
    /* Vector accumulator = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Reset x_ptr to start of x for each row */
    movq    %rcx, %rdi        /* x_ptr = x base */

.phase1_vec_loop:
    /* Load 4 doubles from x and 4 from A */
    vmovupd (%rdi), %ymm1
    vmovupd (%r11), %ymm2
    /* Fused multiply-add: ymm0 += ymm1 * ymm2 */
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $32, %rdi         /* x_ptr  += 4*8 */
    addq    $32, %r11         /* row_ptr+= 4*8 */
    cmpq    %rdx, %rdi
    jne     .phase1_vec_loop

    /* --------------------------------------------------------
     * Horizontal reduction of ymm0 -> xmm0 (sum of 4 elements)
     * ------------------------------------------------------ */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* xmm0[63:0] = total sum */

    /* --------------------------------------------------------
     * Remainder loop for n % 4 != 0
     * ------------------------------------------------------ */
    movq    %r14, %rax        /* rax = n_vec */
    cmpq    %rsi, %rax
    jge     .phase1_store_tmp

.phase1_rem_loop:
    vmovsd  (%rdi), %xmm1
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rdi
    addq    $8, %r11
    incq    %rax
    cmpq    %rsi, %rax
    jl      .phase1_rem_loop

.phase1_store_tmp:
    vmovsd  %xmm0, (%r9)      /* store tmp[i] */
    addq    $8, %r9           /* tmp_ptr++ */

    decq    %r15
    jnz     .phase1_outer

    /* ------------------------------------------------------------
     * Phase 2: y = A^T * tmp
     *   First zero y (length n)
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = 0 */
    movq    %r8, %rdi                 /* y_ptr = y base */
    leaq    (%r8,%r14,8), %rax        /* end_ptr_y = y_base + n_vec*8 */

.phase2_zero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    cmpq    %rax, %rdi
    jne     .phase2_zero_vec

    /* Scalar zero for remainder */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r14, %rax                /* rax = n_vec */
    cmpq    %rsi, %rax
    jge     .phase2_outer_init

.phase2_zero_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    incq    %rax
    cmpq    %rsi, %rax
    jl      .phase2_zero_scalar

    /* --------------------------------------------------------
     * Phase 2 outer loop over rows (m iterations), counter in R13
     *   row_ptr in R11 (reset to A base), tmp_ptr in R9 (reset to tmp base)
     * ------------------------------------------------------ */
.phase2_outer_init:
    movq    %rbx, %r11        /* row_ptr = A base */
    movq    %r12, %r9         /* tmp_ptr = tmp base */

.phase2_outer:
    /* Broadcast tmp[i] to ymm0 for vector FMA, also keep scalar in xmm3 */
    vbroadcastsd (%r9), %ymm0
    vmovsd       (%r9), %xmm3
    addq         $8, %r9      /* tmp_ptr++ */

    movq    %r8, %rdi                 /* y_ptr = y base */
    leaq    (%r8,%r14,8), %rax        /* end_ptr_y = y_base + n_vec*8 */

.phase2_vec_loop:
    /* Load 4 elements of A row and 4 elements of y */
    vmovupd (%r11), %ymm1             /* A[i, j:j+3] */
    vmovupd (%rdi), %ymm2             /* y[j:j+3]    */
    /* y += tmp[i] * A  (FMA) */
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdi)             /* store back */

    addq    $32, %r11
    addq    $32, %rdi
    cmpq    %rax, %rdi
    jne     .phase2_vec_loop

    /* --------------------------------------------------------
     * Remainder loop for n % 4 != 0
     * ------------------------------------------------------ */
    movq    %r14, %rax                /* rax = n_vec */
    cmpq    %rsi, %rax
    jge     .phase2_next_row

.phase2_rem_loop:
    vmovsd  (%r11), %xmm1             /* A[i,j] */
    vmovsd  (%rdi), %xmm2             /* y[j]   */
    vmulsd  %xmm3, %xmm1, %xmm1       /* tmp[i] * A[i,j] */
    vaddsd  %xmm1, %xmm2, %xmm2       /* y[j] += ... */
    vmovsd  %xmm2, (%rdi)             /* store */

    addq    $8, %r11
    addq    $8, %rdi
    incq    %rax
    cmpq    %rsi, %rax
    jl      .phase2_rem_loop

.phase2_next_row:
    decq    %r13
    jnz     .phase2_outer

    /* ------------------------------------------------------------
     * Epilogue: clean up AVX state, restore registers, return
     * ---------------------------------------------------------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   atax, .-atax
