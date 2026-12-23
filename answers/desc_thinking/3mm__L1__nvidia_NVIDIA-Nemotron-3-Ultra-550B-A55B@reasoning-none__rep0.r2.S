/*
 * Optimized x86-64 assembly implementation of matrix multiplication chain:
 * E = A * B, F = C * D, G = E * F
 * 
 * Uses AVX2 for 256-bit vector operations (4 doubles per vector)
 * Implements tiled/blocked matrix multiplication with register blocking
 * for improved cache utilization and instruction-level parallelism.
 */

.section .rodata
.align 32

.section .text
.align 16
.globl mm3
.type mm3, @function

mm3:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Register allocation:
     * %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
     * %r8  = nm, %r9 = E, %r10 = A, %r11 = B
     * Stack: F (8 bytes), C (16 bytes), D (24 bytes), G (32 bytes) relative to original RSP
     * After 6 pushes (48 bytes), stack args are at 48+8=56, 48+16=64, 48+24=72, 48+32=80
     */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */
    movq    %r8, %rbp         /* nm */
    /* %r9 = E, %r10 = A, %r11 = B already in place */
    
    /* Load stack arguments (after 6 pushes = 48 bytes offset) */
    movq    56(%rsp), %r8     /* F */
    movq    64(%rsp), %rdi    /* C */
    movq    72(%rsp), %rsi    /* D */
    movq    80(%rsp), %rcx    /* G */
    
    /* Save all pointers to stack frame */
    subq    $64, %rsp         /* Allocate space for saved pointers */
    movq    %r9, 0(%rsp)      /* E */
    movq    %r10, 8(%rsp)     /* A */
    movq    %r8, 16(%rsp)     /* F */
    movq    %rdi, 24(%rsp)    /* C */
    movq    %rsi, 32(%rsp)    /* D */
    movq    %rcx, 40(%rsp)    /* G */
    movq    %r11, 48(%rsp)    /* B */
    
    /* ============================================
     * Step 1: Compute E = A * B (ni x nj)
     * A: ni x nk, B: nk x nj, E: ni x nj
     * ============================================ */
    movq    %r12, %rdi        /* M = ni */
    movq    %r13, %rsi        /* N = nj */
    movq    %r14, %rdx        /* K = nk */
    movq    8(%rsp), %r8      /* A */
    movq    48(%rsp), %r9     /* B */
    movq    0(%rsp), %rcx     /* C = E */
    call    matmul_avx2
    
    /* ============================================
     * Step 2: Compute F = C * D (nj x nl)
     * C: nj x nm, D: nm x nl, F: nj x nl
     * ============================================ */
    movq    %r13, %rdi        /* M = nj */
    movq    %r15, %rsi        /* N = nl */
    movq    %rbp, %rdx        /* K = nm */
    movq    24(%rsp), %r8     /* A = C */
    movq    32(%rsp), %r9     /* B = D */
    movq    16(%rsp), %rcx    /* C = F */
    call    matmul_avx2
    
    /* ============================================
     * Step 3: Compute G = E * F (ni x nl)
     * E: ni x nj, F: nj x nl, G: ni x nl
     * ============================================ */
    movq    %r12, %rdi        /* M = ni */
    movq    %r15, %rsi        /* N = nl */
    movq    %r13, %rdx        /* K = nj */
    movq    0(%rsp), %r8      /* A = E */
    movq    16(%rsp), %r9     /* B = F */
    movq    40(%rsp), %rcx    /* C = G */
    call    matmul_avx2
    
    /* Clean up stack frame */
    addq    $64, %rsp
    
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ============================================
 * AVX2 Matrix Multiplication Kernel
 * Input: %rdi = M (rows of A/C), %rsi = N (cols of B/C)
 *        %rdx = K (common dimension)
 *        %r8  = A matrix, %r9 = B matrix, %rcx = C matrix (output)
 * Uses tiled multiplication with 8x8 output tiles
 * ============================================ */
.align 16
.type matmul_avx2, @function
matmul_avx2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq    %r15
    
    movq    %rdi, %r12    /* M */
    movq    %rsi, %r13    /* N */
    movq    %rdx, %r14    /* K */
    movq    %r8, %r15     /* A */
    movq    %r9, %rbp     /* B */
    movq    %rcx, %r8     /* C */
    
    /* Precompute leading dimensions */
    movq    %r14, %r9     /* lda = K */
    movq    %r13, %r10    /* ldb = N */
    movq    %r13, %r11    /* ldc = N */
    
    /* Outer loop over M dimension (tiles of 8) */
    xorq    %rax, %rax    /* i = 0 */
.loop_m:
    cmpq    %r12, %rax
    jge     .end_m
    
    /* Inner loop over N dimension (tiles of 8) */
    xorq    %rbx, %rbx    /* j = 0 */
.loop_n:
    cmpq    %r13, %rbx
    jge     .end_n
    
    /* Initialize 8x8 accumulator tile to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    vxorpd  %ymm12, %ymm12, %ymm12
    vxorpd  %ymm13, %ymm13, %ymm13
    vxorpd  %ymm14, %ymm14, %ymm14
    vxorpd  %ymm15, %ymm15, %ymm15
    vxorpd  %ymm16, %ymm16, %ymm16
    vxorpd  %ymm17, %ymm17, %ymm17
    vxorpd  %ymm18, %ymm18, %ymm18
    vxorpd  %ymm19, %ymm19, %ymm19
    
    /* Loop over K dimension (tiles of 4) */
    xorq    %rcx, %rcx    /* k = 0 */
.loop_k:
    cmpq    %r14, %rcx
    jge     .end_k
    
    /* Compute actual tile sizes for edge cases */
    movq    %r12, %rdi
    subq    %rax, %rdi
    cmpq    $8, %rdi
    jg      .tile_m_8
    movq    %rdi, %rdi
    jmp     .tile_m_done
.tile_m_8:
    movq    $8, %rdi
.tile_m_done:
    /* %rdi = tile_m = min(8, M-i) */
    
    movq    %r13, %rsi
    subq    %rbx, %rsi
    cmpq    $8, %rsi
    jg      .tile_n_8
    movq    %rsi, %rsi
    jmp     .tile_n_done
.tile_n_8:
    movq    $8, %rsi
.tile_n_done:
    /* %rsi = tile_n = min(8, N-j) */
    
    movq    %r14, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jg      .tile_k_4
    movq    %rdx, %rdx
    jmp     .tile_k_done
.tile_k_4:
    movq    $4, %rdx
.tile_k_done:
    /* %rdx = tile_k = min(4, K-k) */
    
    /* Process k dimension in chunks of 4 */
    movq    $0, %rdi          /* kk = 0 */
.loop_kk:
    cmpq    %rdx, %rdi
    jge     .end_kk
    
    /* Load A column kk for rows i..i+tile_m-1 */
    /* A is row-major: A[row][kk] at row*lda + kk */
    movq    %rax, %rsi        /* row = i */
    imulq   %r9, %rsi         /* i * lda */
    addq    %rcx, %rsi        /* + k */
    addq    %rdi, %rsi        /* + kk */
    leaq    (%r15, %rsi, 8), %rsi  /* A + (i*lda + k + kk)*8 */
    
    /* Load B row kk for columns j..j+tile_n-1 */
    movq    %rcx, %r11
    addq    %rdi, %r11        /* k + kk */
    imulq   %r10, %r11        /* (k+kk) * ldb */
    addq    %rbx, %r11        /* + j */
    leaq    (%rbp, %r11, 8), %r11  /* B + ((k+kk)*ldb + j)*8 */
    
    /* Load B row (up to 8 elements = 2 YMM registers) */
    /* We need to handle tile_n <= 8 */
    vmovupd (%r11), %ymm20    /* B[kk][j..j+3] */
    vmovupd 32(%r11), %ymm21  /* B[kk][j+4..j+7] */
    
    /* Process up to 8 rows of A */
    /* We'll use a jump table or conditional execution for each row */
    
    /* Row 0 */
    cmpq    $1, %rdi
    jl      .skip_row0
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm0   /* acc[0][0:3] += A[0]*B[0:3] */
    vfmadd231pd %ymm21, %ymm0, %ymm1   /* acc[0][4:7] += A[0]*B[4:7] */
    vmovapd %ymm0, %ymm22
    vmovapd %ymm1, %ymm23
    jmp     .row0_done
.skip_row0:
    vxorpd  %ymm22, %ymm22, %ymm22
    vxorpd  %ymm23, %ymm23, %ymm23
.row0_done:
    
    /* Row 1 */
    leaq    8(%rsi), %rsi
    cmpq    $2, %rdi
    jl      .skip_row1
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm2
    vfmadd231pd %ymm21, %ymm0, %ymm3
    vmovapd %ymm2, %ymm24
    vmovapd %ymm3, %ymm25
    jmp     .row1_done
.skip_row1:
    vxorpd  %ymm24, %ymm24, %ymm24
    vxorpd  %ymm25, %ymm25, %ymm25
.row1_done:
    
    /* Row 2 */
    leaq    8(%rsi), %rsi
    cmpq    $3, %rdi
    jl      .skip_row2
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm4
    vfmadd231pd %ymm21, %ymm0, %ymm5
    vmovapd %ymm4, %ymm26
    vmovapd %ymm5, %ymm27
    jmp     .row2_done
.skip_row2:
    vxorpd  %ymm26, %ymm26, %ymm26
    vxorpd  %ymm27, %ymm27, %ymm27
.row2_done:
    
    /* Row 3 */
    leaq    8(%rsi), %rsi
    cmpq    $4, %rdi
    jl      .skip_row3
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm6
    vfmadd231pd %ymm21, %ymm0, %ymm7
    vmovapd %ymm6, %ymm28
    vmovapd %ymm7, %ymm29
    jmp     .row3_done
.skip_row3:
    vxorpd  %ymm28, %ymm28, %ymm28
    vxorpd  %ymm29, %ymm29, %ymm29
.row3_done:
    
    /* Row 4 */
    leaq    8(%rsi), %rsi
    cmpq    $5, %rdi
    jl      .skip_row4
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm8
    vfmadd231pd %ymm21, %ymm0, %ymm9
    vmovapd %ymm8, %ymm30
    vmovapd %ymm9, %ymm31
    jmp     .row4_done
.skip_row4:
    vxorpd  %ymm30, %ymm30, %ymm30
    vxorpd  %ymm31, %ymm31, %ymm31
.row4_done:
    
    /* Row 5 */
    leaq    8(%rsi), %rsi
    cmpq    $6, %rdi
    jl      .skip_row5
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm10
    vfmadd231pd %ymm21, %ymm0, %ymm11
    vmovapd %ymm10, %ymm0
    vmovapd %ymm11, %ymm1
    vmovapd %ymm0, %ymm22  /* Temporarily store */
    vmovapd %ymm1, %ymm23
    jmp     .row5_done
.skip_row5:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vmovapd %ymm0, %ymm22
    vmovapd %ymm1, %ymm23
.row5_done:
    
    /* Row 6 */
    leaq    8(%rsi), %rsi
    cmpq    $7, %rdi
    jl      .skip_row6
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm2
    vfmadd231pd %ymm21, %ymm0, %ymm3
    vmovapd %ymm2, %ymm24
    vmovapd %ymm3, %ymm25
    jmp     .row6_done
.skip_row6:
    vxorpd  %ymm24, %ymm24, %ymm24
    vxorpd  %ymm25, %ymm25, %ymm25
.row6_done:
    
    /* Row 7 */
    leaq    8(%rsi), %rsi
    cmpq    $8, %rdi
    jl      .skip_row7
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm20, %ymm0, %ymm4
    vfmadd231pd %ymm21, %ymm0, %ymm5
    vmovapd %ymm4, %ymm26
    vmovapd %ymm5, %ymm27
    jmp     .row7_done
.skip_row7:
    vxorpd  %ymm26, %ymm26, %ymm26
    vxorpd  %ymm27, %ymm27, %ymm27
.row7_done:
    
    /* Accumulate results from this kk iteration */
    vaddpd  %ymm22, %ymm0, %ymm0
    vaddpd  %ymm23, %ymm1, %ymm1
    vaddpd  %ymm24, %ymm2, %ymm2
    vaddpd  %ymm25, %ymm3, %ymm3
    vaddpd  %ymm26, %ymm4, %ymm4
    vaddpd  %ymm27, %ymm5, %ymm5
    vaddpd  %ymm28, %ymm6, %ymm6
    vaddpd  %ymm29, %ymm7, %ymm7
    vaddpd  %ymm30, %ymm8, %ymm8
    vaddpd  %ymm31, %ymm9, %ymm9
    
    incq    %rdi
    jmp     .loop_kk
.end_kk:
    
    addq    $4, %rcx
    jmp     .loop_k
.end_k:
    
    /* Store accumulator tile to C */
    /* C is row-major: C[i][j] at i*ldc + j */
    movq    %rax, %rdi
    imulq   %r11, %rdi
    addq    %rbx, %rdi
    leaq    (%r8, %rdi, 8), %rdi  /* C + (i*ldc + j)*8 */
    
    /* Store up to 8 rows x up to 8 columns */
    /* We need to handle tile_m and tile_n properly */
    
    /* Row 0 */
    cmpq    $1, %r12
    jl      .store_done
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 1 */
    cmpq    $2, %r12
    jl      .store_done
    vmovupd %ymm2, (%rdi)
    vmovupd %ymm3, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 2 */
    cmpq    $3, %r12
    jl      .store_done
    vmovupd %ymm4, (%rdi)
    vmovupd %ymm5, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 3 */
    cmpq    $4, %r12
    jl      .store_done
    vmovupd %ymm6, (%rdi)
    vmovupd %ymm7, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 4 */
    cmpq    $5, %r12
    jl      .store_done
    vmovupd %ymm8, (%rdi)
    vmovupd %ymm9, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 5 */
    cmpq    $6, %r12
    jl      .store_done
    vmovupd %ymm10, (%rdi)
    vmovupd %ymm11, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 6 */
    cmpq    $7, %r12
    jl      .store_done
    vmovupd %ymm12, (%rdi)
    vmovupd %ymm13, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 7 */
    cmpq    $8, %r12
    jl      .store_done
    vmovupd %ymm14, (%rdi)
    vmovupd %ymm15, 32(%rdi)
    
.store_done:
    
    /* Next N tile */
    addq    $8, %rbx
    jmp     .loop_n
.end_n:
    
    /* Next M tile */
    addq    $8, %rax
    jmp     .loop_m
.end_m:
    
    /* Restore and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
.size matmul_avx2, .-matmul_avx2
