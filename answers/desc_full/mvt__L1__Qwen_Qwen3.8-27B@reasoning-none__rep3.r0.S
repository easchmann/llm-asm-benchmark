    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $48, %rsp              /* space for temporaries */

    /* Args:
       %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    */
    movq    %rdi, %r12      /* n */
    movq    %rsi, %r13      /* x1 */
    movq    %rdx, %r14      /* x2 */
    movq    %rcx, %r15      /* y_1 */
    movq    %r8,  %r11      /* y_2 */
    /* %r9 = A */

    /* ============ Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ============ */
    
    /* Process rows 4 at a time, columns 4 at a time */
    movq    $0, %rbx        /* row group index */
    
    cmpq    $4, %r12
    jl      .L1_tail_rows
    
.L1_4rows:
    /* 4 rows: rbx, rbx+1, rbx+2, rbx+3 */
    xorpd   %xmm0, %xmm0    /* acc0 */
    xorpd   %xmm1, %xmm1    /* acc1 */
    xorpd   %xmm2, %xmm2    /* acc2 */
    xorpd   %xmm3, %xmm3    /* acc3 */
    
    /* Compute row bases */
    movq    %r12, %rax
    shlq    $3, %rax        /* rax = n*8 = row stride */
    movq    %rbx, %rdx
    imulq   %r12, %rdx
    shlq    $3, %rdx
    leaq    (%r9, %rdx), %rdx   /* row0_base */
    movq    %rdx, -8(%rsp)
    leaq    (%rdx, %rax), %rax  /* row1_base */
    movq    %rax, -16(%rsp)
    leaq    (%rax, %rax, 2), %rax /* row3_base = row0 + 3*stride... wait */
    /* row0 + 2*stride */
    movq    -8(%rsp), %rcx
    leaq    (%rcx, %rax), %rcx   /* hmm, rax is row0+2*stride? No. */
    
    /* Let me compute differently:
       row0 = A + rbx*n*8
       row1 = row0 + n*8
       row2 = row1 + n*8
       row3 = row2 + n*8
    */
    movq    %r12, %rax
    shlq    $3, %rax        /* rax = stride = n*8 */
    movq    %rbx, %rdx
    imulq   %r12, %rdx
    shlq    $3, %rdx
    leaq    (%r9, %rdx), %rdx   /* row0 */
    leaq    (%rdx, %rax), %rax  /* row1 */
    leaq    (%rax, %rax, 1), %rax /* row2... no, rax+2*rax=3*rax? */
    /* Let me just use two temporaries */
    movq    %rdx, -8(%rsp)       /* row0 */
    leaq    (%rdx, %rax), %rax  /* rax = row0 + stride = row1 */
    movq    %rax, -16(%rsp)
    leaq    (%rax, %rax, 1), %rax /* rax = row1 + 2*row1? No. */
    /* Ugh, let me just do it step by step */
    movq    -8(%rsp), %rdx      /* row0 */
    movq    %r12, %rax
    shlq    $3, %rax            /* rax = stride */
    leaq    (%rdx, %rax), %rax  /* rax = row1 */
    movq    %rax, -16(%rsp)
    leaq    (%rax, %rax, 1), %rax /* No! */
    /* row2 = row1 + stride */
    movq    -16(%rsp), %rax
    /* I need stride again */
    movq    %r12, %rcx
    shlq    $3, %rcx            /* rcx = stride */
    leaq    (%rax, %rcx), %rax  /* rax = row2 */
    movq    %rax, -24(%rsp)
    leaq    (%rax, %rcx), %rax  /* rax = row3 */
    movq    %rax, -32(%rsp)
    
    /* j loop */
    movq    $0, %rax            /* j */
    
.L1_j_loop:
    leaq    4(%rax), %rdx
    cmpq    %r12, %rdx
    jge     .L1_j_tail
    
    /* Load y_1[j..j+3] */
    movq    %r15, %rdx
    leaq    (%rdx, %rax, 8), %rdx
    vmovupd %ymm0, (%rdx)
    
    /* Row 0 */
    movq    -8(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    vmovupd %ymm1, (%rdx)
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Hsum */
    vmovupd %ymm1, -40(%rsp)
    movq    -40(%rsp), %xmm2
    movq    -32(%rsp), %xmm3
    addpd   %xmm3, %xmm2
    shufpd  $1, %xmm2, %xmm2
    addpd   %xmm2, -40(%rsp)
    /* Hmm, -40(%rsp) was overwritten. Let me store hsum to a temp */
    
    /* This is getting really messy. Let me just use a helper approach.
       For now, let me compute hsum and add to acc. */
    
    /* Store products to -48(%rsp) to -17(%rsp) (32 bytes) */
    vmovupd %ymm1, -48(%rsp)
    /* a=-48, b=-40, c=-32, d=-24 */
    movq    -48(%rsp), %xmm2
    movq    -40(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movq    -32(%rsp), %xmm3
    movq    -24(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    
    /* Row 1 */
    movq    -16(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    vmovupd %ymm1, (%rdx)
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, -48(%rsp)
    movq    -48(%rsp), %xmm2
    movq    -40(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movq    -32(%rsp), %xmm3
    movq    -24(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    
    /* Row 2 */
    movq    -24(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    vmovupd %ymm1, (%rdx)
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, -48(%rsp)
    movq    -48(%rsp), %xmm2
    movq    -40(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movq    -32(%rsp), %xmm3
    movq    -24(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm2
    
    /* Row 3 */
    movq    -32(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    vmovupd %ymm1, (%rdx)
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, -48(%rsp)
    movq    -48(%rsp), %xmm2
    movq    -40(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movq    -32(%rsp), %xmm3
    movq    -24(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm3
    
    addq    $4, %rax
    jmp     .L1_j_loop
    
.L1_j_tail:
    /* Handle remaining elements */
    movq    %r12, %rdx
    subq    %rax, %rdx
    jz      .L1_j_done
    
.L1_tail_loop:
    /* y_1[j] */
    movq    %r15, %rdx
    leaq    (%rdx, %rax, 8), %rdx
    movsd   (%rdx), %xmm4
    
    /* Row 0 */
    movq    -8(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    movsd   (%rdx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm0
    
    /* Row 1 */
    movq    -16(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    movsd   (%rdx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm1
    
    /* Row 2 */
    movq    -24(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    movsd   (%rdx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    
    /* Row 3 */
    movq    -32(%rsp), %rdx
    leaq    (%rdx, %rax, 8), %rdx
    movsd   (%rdx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .L1_tail_loop
    
.L1_j_done:
    /* Write back */
    movq    %r13, %rdx
    leaq    (%rdx, %rbx, 8), %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $8, %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $8, %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $8, %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .L1_4rows
    
.L1_tail_rows:
    /* Handle remaining rows one at a time */
    cmpq    %r12, %rbx
    jge     .L1_done
    
.L1_tail_row_loop:
    xorpd   %xmm0, %xmm0
    movq    $0, %rax
    
.L1_tail_row_inner:
    cmpq    %r12, %rax
    jge     .L1_tail_row_inner_done
    
    /* A[rbx*n + j] */
    movq    %r12, %rdx
    imulq   %rbx, %rdx
    addq    %rax, %rdx
    shllq   $3, %rdx
    leaq    (%r9, %rdx), %rdx
    movsd   (%rdx), %xmm1
    
    /* y_1[j] */
    movq    %r15, %rcx
    movq    %rax, %rsi
    shllq   $3, %rsi
    leaq    (%rcx, %rsi), %rcx
    movsd   (%rcx), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    addq    $1, %rax
    jmp     .L1_tail_row_inner
    
.L1_tail_row_inner_done:
    movq    %r13, %rdx
    leaq    (%rdx, %rbx, 8), %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jl      .L1_tail_row_loop
    
.L1_done:
    /* ============ Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] ============ */
    
    movq    $0, %rbx        /* col group index */
    
    cmpq    $4, %r12
    jl      .L2_tail_cols
    
.L2_4cols:
    xorpd   %xmm0, %xmm0    /* acc0 */
    xorpd   %xmm1, %xmm1    /* acc1 */
    xorpd   %xmm2, %xmm2    /* acc2 */
    xorpd   %xmm3, %xmm3    /* acc3 */
    
    /* For each row j */
    movq    $0, %rax        /* j */
    
.L2_row_loop:
    cmpq    %r12, %rax
    jge     .L2_row_done
    
    /* y_2[j] */
    movq    %r11, %rdx
    movq    %rax, %rcx
    shllq   $3, %rcx
    leaq    (%rdx, %rcx), %rdx
    movsd   (%rdx), %xmm4
    
    /* A row j base */
    movq    %r12, %rdx
    imulq   %rax, %rdx
    shllq   $3, %rdx
    leaq    (%r9, %rdx), %rdx
    
    /* A[j][rbx] */
    movq    %rbx, %rcx
    shllq   $3, %rcx
    leaq    (%rdx, %rcx), %rcx
    movsd   (%rcx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm0
    
    /* A[j][rbx+1] */
    addq    $8, %rcx
    movsd   (%rcx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm1
    
    /* A[j][rbx+2] */
    addq    $8, %rcx
    movsd   (%rcx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    
    /* A[j][rbx+3] */
    addq    $8, %rcx
    movsd   (%rcx), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3
    
    addq    $1, %rax
    jmp     .L2_row_loop
    
.L2_row_done:
    /* Write back */
    movq    %r14, %rdx
    leaq    (%rdx, %rbx, 8), %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $8, %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $8, %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm2, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $8, %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .L2_4cols
    
.L2_tail_cols:
    cmpq    %r12, %rbx
    jge     .L2_done
    
.L2_tail_col_loop:
    xorpd   %xmm0, %xmm0
    movq    $0, %rax
    
.L2_tail_col_inner:
    cmpq    %r12, %rax
    jge     .L2_tail_col_inner_done
    
    /* A[j*n + rbx] */
    movq    %r12, %rdx
    imulq   %rax, %rdx
    addq    %rbx, %rdx
    shllq   $3, %rdx
    leaq    (%r9, %rdx), %rdx
    movsd   (%rdx), %xmm1
    
    /* y_2[j] */
    movq    %r11, %rcx
    movq    %rax, %rsi
    shllq   $3, %rsi
    leaq    (%rcx, %rsi), %rcx
    movsd   (%rcx), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    addq    $1, %rax
    jmp     .L2_tail_col_inner
    
.L2_tail_col_inner_done:
    movq    %r14, %rdx
    leaq    (%rdx, %rbx, 8), %rdx
    movsd   (%rdx), %xmm5
    addsd   %xmm0, %xmm5
    movsd   %xmm5, (%rdx)
    
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jl      .L2_tail_col_loop
    
.L2_done:
    addq    $48, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
