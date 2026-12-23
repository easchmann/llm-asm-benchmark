/* trmv.S - Lower triangular matrix-vector multiplication y = L*x
 * L is n x n row-major lower triangular (j <= i), x and y are vectors of length n.
 * void trmv(long n, const double *L, const double *x, double *y)
 */
.section .text
.balign 32
.globl trmv
.type trmv, @function
trmv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %rbp        /* rbp = L */
    movq    %rdx, %r12        /* r12 = x */
    movq    %rcx, %r13        /* r13 = y */

    /* Compute row stride in bytes: n * 8 */
    movq    %rbx, %r14
    shlq    $3, %r14          /* r14 = n * 8 */

    /* block_start = 0 */
    xorq    %r15, %r15

    /* Early exit if n <= 0 (spec says n>=1, but be safe) */
    testq   %rbx, %rbx
    jle     .Lend

.Lblock_loop:
    /* Check if block_start >= n */
    cmpq    %r15, %rbx
    jle     .Lend

    /* block_end = min(block_start + 4, n) */
    movq    %r15, %rax
    addq    $4, %rax
    cmpq    %rax, %rbx
    cmovg   %rbx, %rax        /* rax = block_end */

    /* num_rows = block_end - block_start */
    movq    %rax, %rcx
    subq    %r15, %rcx        /* rcx = num_rows (1..4) */

    /* common_len = (block_start + 1) rounded down to multiple of 4 */
    movq    %r15, %rsi
    incq    %rsi
    andq    $-4, %rsi         /* rsi = common_len */

    /* Initialize vector accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0   /* row 0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* row 1 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* row 2 */
    vxorpd  %ymm3, %ymm3, %ymm3   /* row 3 */

    /* Initialize scalar accumulators for remainder to zero */
    vxorpd  %xmm4, %xmm4, %xmm4   /* row 0 */
    vxorpd  %xmm5, %xmm5, %xmm5   /* row 1 */
    vxorpd  %xmm6, %xmm6, %xmm6   /* row 2 */
    vxorpd  %xmm7, %xmm7, %xmm7   /* row 3 */

    /* Precompute row bases for up to 4 rows */
    /* row0_base = L + block_start * (n*8) */
    movq    %r15, %rax
    imulq   %r14, %rax
    addq    %rbp, %rax
    movq    %rax, %r8             /* r8 = row0_base */
    addq    %r14, %rax
    movq    %rax, %r9             /* r9 = row1_base */
    addq    %r14, %rax
    movq    %rax, %r10            /* r10 = row2_base */
    addq    %r14, %rax
    movq    %rax, %r11            /* r11 = row3_base */

    /* Vectorized loop over common columns (step 4) */
    testq   %rsi, %rsi
    jz      .Lvector_done

    xorq    %rdx, %rdx            /* j = 0 */
.Lvector_loop:
    /* Load x[j..j+3] into ymm8 (avoid clobbering scalar accumulators in xmm4..xmm7) */
    vmovupd (%r12,%rdx,8), %ymm8

    /* Row 0 */
    cmpq    $1, %rcx
    jl      .Lskip_row0_vec
    vmovupd (%r8,%rdx,8), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
.Lskip_row0_vec:

    /* Row 1 */
    cmpq    $2, %rcx
    jl      .Lskip_row1_vec
    vmovupd (%r9,%rdx,8), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm1, %ymm1
.Lskip_row1_vec:

    /* Row 2 */
    cmpq    $3, %rcx
    jl      .Lskip_row2_vec
    vmovupd (%r10,%rdx,8), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm2, %ymm2
.Lskip_row2_vec:

    /* Row 3 */
    cmpq    $4, %rcx
    jl      .Lskip_row3_vec
    vmovupd (%r11,%rdx,8), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3
.Lskip_row3_vec:

    addq    $4, %rdx
    cmpq    %rdx, %rsi
    jg      .Lvector_loop

.Lvector_done:
    /* ----- Remainder handling for each row (scalar) ----- */
    /* common_len is in rsi, num_rows in rcx */

    /* Row 0 */
    cmpq    $1, %rcx
    jl      .Lrow0_rem_done
    movq    %r8, %rdi             /* row_base */
    movq    %rsi, %rdx            /* j = common_len */
    movq    %r15, %rax
    incq    %rax                  /* row_len = block_start + 1 */
.Lrow0_rem_loop:
    cmpq    %rax, %rdx
    jge     .Lrow0_rem_done
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmovsd  (%r12,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    incq    %rdx
    jmp     .Lrow0_rem_loop
.Lrow0_rem_done:

    /* Row 1 */
    cmpq    $2, %rcx
    jl      .Lrow1_rem_done
    movq    %r9, %rdi
    movq    %rsi, %rdx
    movq    %r15, %rax
    addq    $2, %rax              /* row_len = block_start + 2 */
.Lrow1_rem_loop:
    cmpq    %rax, %rdx
    jge     .Lrow1_rem_done
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmovsd  (%r12,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %rdx
    jmp     .Lrow1_rem_loop
.Lrow1_rem_done:

    /* Row 2 */
    cmpq    $3, %rcx
    jl      .Lrow2_rem_done
    movq    %r10, %rdi
    movq    %rsi, %rdx
    movq    %r15, %rax
    addq    $3, %rax              /* row_len = block_start + 3 */
.Lrow2_rem_loop:
    cmpq    %rax, %rdx
    jge     .Lrow2_rem_done
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmovsd  (%r12,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    incq    %rdx
    jmp     .Lrow2_rem_loop
.Lrow2_rem_done:

    /* Row 3 */
    cmpq    $4, %rcx
    jl      .Lrow3_rem_done
    movq    %r11, %rdi
    movq    %rsi, %rdx
    movq    %r15, %rax
    addq    $4, %rax              /* row_len = block_start + 4 */
.Lrow3_rem_loop:
    cmpq    %rax, %rdx
    jge     .Lrow3_rem_done
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmovsd  (%r12,%rdx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    incq    %rdx
    jmp     .Lrow3_rem_loop
.Lrow3_rem_done:

    /* ----- Horizontal reduction of vector accumulators and store ----- */
    /* Use xmm8 as temporary for high 128-bit extraction */

    /* Row 0: reduce ymm0 and add to xmm4, store to y[block_start] */
    cmpq    $1, %rcx
    jl      .Lstore_row1
    vextractf128 $1, %ymm0, %xmm8     /* high 128 bits (elements 2,3) */
    vaddpd       %xmm8, %xmm0, %xmm0  /* add low and high halves */
    vhaddpd      %xmm0, %xmm0, %xmm0  /* horizontal add -> sum in low 64 */
    vaddsd       %xmm0, %xmm4, %xmm4
    vmovsd       %xmm4, (%r13,%r15,8)

.Lstore_row1:
    /* Row 1 */
    cmpq    $2, %rcx
    jl      .Lstore_row2
    vextractf128 $1, %ymm1, %xmm8
    vaddpd       %xmm8, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vaddsd       %xmm1, %xmm5, %xmm5
    vmovsd       %xmm5, 8(%r13,%r15,8)

.Lstore_row2:
    /* Row 2 */
    cmpq    $3, %rcx
    jl      .Lstore_row3
    vextractf128 $1, %ymm2, %xmm8
    vaddpd       %xmm8, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    vaddsd       %xmm2, %xmm6, %xmm6
    vmovsd       %xmm6, 16(%r13,%r15,8)

.Lstore_row3:
    /* Row 3 */
    cmpq    $4, %rcx
    jl      .Lblock_next
    vextractf128 $1, %ymm3, %xmm8
    vaddpd       %xmm8, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    vaddsd       %xmm3, %xmm7, %xmm7
    vmovsd       %xmm7, 24(%r13,%r15,8)

.Lblock_next:
    /* Next block */
    addq    $4, %r15
    jmp     .Lblock_loop

.Lend:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
