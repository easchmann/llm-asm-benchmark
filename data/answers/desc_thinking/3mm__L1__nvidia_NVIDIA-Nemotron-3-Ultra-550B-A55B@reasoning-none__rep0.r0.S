/*
 * Optimized x86-64 assembly implementation of matrix multiplication chain:
 * E = A * B, F = C * D, G = E * F
 * 
 * Uses AVX2 for 256-bit vector operations (4 doubles per vector)
 * Implements tiled/blocked matrix multiplication with register blocking
 * for improved cache utilization and instruction-level parallelism.
 */

#include <immintrin.h>

/* Tile sizes for register blocking */
#define TILE_M 8    /* Rows of A/E processed at once */
#define TILE_N 8    /* Columns of B/F processed at once */
#define TILE_K 4    /* Depth of K dimension processed at once */

.section .rodata
.align 32
/* Broadcast constants */
const_zero:
    .quad 0, 0, 0, 0
const_one:
    .quad 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000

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
     * Stack: F (8 bytes), C (16 bytes), D (24 bytes), G (32 bytes)
     */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */
    movq    %r8, %rbp         /* nm */
    movq    %r9, %r9          /* E */
    movq    %r10, %r10        /* A */
    movq    %r11, %r11        /* B */
    
    /* Load stack arguments */
    movq    48(%rsp), %r8     /* F */
    movq    56(%rsp), %r11    /* C (temporarily in r11) */
    movq    64(%rsp), %rdi    /* D */
    movq    72(%rsp), %rsi    /* G */
    
    /* Save all pointers */
    movq    %r9, -8(%rsp)     /* E */
    movq    %r10, -16(%rsp)   /* A */
    movq    %r8, -24(%rsp)    /* F */
    movq    %r11, -32(%rsp)   /* C */
    movq    %rdi, -40(%rsp)   /* D */
    movq    %rsi, -48(%rsp)   /* G */
    movq    %r11, -56(%rsp)   /* B */
    
    /* ============================================
     * Step 1: Compute E = A * B (ni x nj)
     * A: ni x nk, B: nk x nj, E: ni x nj
     * ============================================ */
    call    matmul_avx2
    
    /* ============================================
     * Step 2: Compute F = C * D (nj x nl)
     * C: nj x nm, D: nm x nl, F: nj x nl
     * ============================================ */
    /* Swap dimensions for C*D */
    movq    %r13, %rdi        /* ni = nj */
    movq    %r15, %rsi        /* nj = nl */
    movq    %rbp, %rdx        /* nk = nm */
    movq    -32(%rsp), %r8    /* A = C */
    movq    -40(%rsp), %r9    /* B = D */
    movq    -24(%rsp), %rcx   /* E = F */
    call    matmul_avx2
    
    /* ============================================
     * Step 3: Compute G = E * F (ni x nl)
     * E: ni x nj, F: nj x nl, G: ni x nl
     * ============================================ */
    movq    %r12, %rdi        /* ni = ni */
    movq    %r15, %rsi        /* nj = nl */
    movq    %r13, %rdx        /* nk = nj */
    movq    -8(%rsp), %r8     /* A = E */
    movq    -24(%rsp), %r9    /* B = F */
    movq    -48(%rsp), %rcx   /* E = G */
    call    matmul_avx2
    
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
    pushq   %r15
    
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
    
    /* Loop over K dimension (tiles of 4) */
    xorq    %rcx, %rcx    /* k = 0 */
.loop_k:
    cmpq    %r14, %rcx
    jge     .end_k
    
    /* Compute actual tile sizes for edge cases */
    movq    %r12, %rdi
    subq    %rax, %rdi
    cmpq    $8, %rdi
    cmovg   %rdi, %rdi
    movq    $8, %rdi
    cmovg   %rdi, %rdi    /* tile_m = min(8, M-i) */
    
    movq    %r13, %rsi
    subq    %rbx, %rsi
    cmpq    $8, %rsi
    cmovg   %rsi, %rsi
    movq    $8, %rsi
    cmovg   %rsi, %rsi    /* tile_n = min(8, N-j) */
    
    movq    %r14, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    cmovg   %rdx, %rdx
    movq    $4, %rdx
    cmovg   %rdi, %rdx    /* tile_k = min(4, K-k) */
    
    /* Load B tile (tile_k x tile_n) into registers */
    /* B is stored row-major: B[k][j] at k*ldb + j */
    /* We need columns of B for efficient access */
    /* For tile_k=4, tile_n=8, we load 4x8 tile */
    /* Transpose on load: each ymm holds 4 elements from 4 rows, same column */
    
    /* Prefetch next B tile */
    prefetcht0  (%rbp, %rcx, 8)
    
    /* Load A tile (tile_m x tile_k) and B tile (tile_k x tile_n) */
    /* Process k dimension in chunks of 4 */
    
    /* Load B columns for k=0..3 */
    /* ymm16-ymm23: B column vectors (4 elements each, broadcast) */
    /* Actually, we load B row by row and broadcast */
    
    /* More efficient: Load B tile into registers transposed */
    /* For each k in tile_k, load 8 elements (2 ymm) of B row */
    
    movq    %rcx, %rdi        /* k offset */
    imulq   %r10, %rdi        /* k * ldb */
    addq    %rbx, %rdi        /* + j */
    leaq    (%rbp, %rdi, 8), %rdi  /* B + (k*ldb + j)*8 */
    
    /* Load B rows for k=0..3 */
    /* We'll broadcast elements of B to multiply with A columns */
    
    /* Instead, use outer product formulation:
     * For kk = 0..tile_k-1:
     *   Load A column kk (tile_m elements) -> broadcast to ymm
     *   Load B row kk (tile_n elements) -> 2 ymm registers
     *   Outer product update accumulators
     */
    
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
    
    /* Process 8 rows of A (tile_m <= 8) */
    /* Broadcast each A element and multiply with B row */
    
    /* Row 0 */
    testq   %r12, %r12
    jle     .skip_row0
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovupd (%r11), %ymm1
    vmovupd 32(%r11), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm3   /* acc[0][0:3] += A[0]*B[0:3] */
    vfmadd231pd %ymm2, %ymm0, %ymm4   /* acc[0][4:7] += A[0]*B[4:7] */
.skip_row0:
    
    /* Row 1 */
    leaq    8(%rsi), %rsi
    subq    $1, %r12
    jle     .skip_row1
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm5   /* acc[1][0:3] */
    vfmadd231pd %ymm2, %ymm0, %ymm6   /* acc[1][4:7] */
.skip_row1:
    
    /* Row 2 */
    leaq    8(%rsi), %rsi
    subq    $1, %r12
    jle     .skip_row2
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm7
    vfmadd231pd %ymm2, %ymm0, %ymm8
.skip_row2:
    
    /* Row 3 */
    leaq    8(%rsi), %rsi
    subq    $1, %r12
    jle     .skip_row3
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm9
    vfmadd231pd %ymm2, %ymm0, %ymm10
.skip_row3:
    
    /* Row 4 */
    leaq    8(%rsi), %rsi
    subq    $1, %r12
    jle     .skip_row4
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm11
    vfmadd231pd %ymm2, %ymm0, %ymm12
.skip_row4:
    
    /* Row 5 */
    leaq    8(%rsi), %rsi
    subq    $1, %r12
    jle     .skip_row5
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm13
    vfmadd231pd %ymm2, %ymm0, %ymm14
.skip_row5:
    
    /* Row 6 */
    leaq    8(%rsi), %rsi
    subq    $1, %r12
    jle     .skip_row6
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm15
    vfmadd231pd %ymm2, %ymm0, %ymm0   /* reuse ymm0 */
    vmovapd %ymm0, %ymm16             /* save to ymm16 */
.skip_row6:
    
    /* Row 7 */
    leaq    8(%rsi), %rsi
    subq    $1, %r12
    jle     .skip_row7
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vfmadd231pd %ymm1, %ymm0, %ymm17
    vfmadd231pd %ymm2, %ymm0, %ymm18
.skip_row7:
    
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
    
    /* Store 8 rows x 8 columns */
    /* Row 0 */
    vmovupd %ymm3, (%rdi)
    vmovupd %ymm4, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 1 */
    vmovupd %ymm5, (%rdi)
    vmovupd %ymm6, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 2 */
    vmovupd %ymm7, (%rdi)
    vmovupd %ymm8, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 3 */
    vmovupd %ymm9, (%rdi)
    vmovupd %ymm10, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 4 */
    vmovupd %ymm11, (%rdi)
    vmovupd %ymm12, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 5 */
    vmovupd %ymm13, (%rdi)
    vmovupd %ymm14, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 6 */
    vmovupd %ymm15, (%rdi)
    vmovupd %ymm16, 32(%rdi)
    leaq    (%rdi, %r11, 8), %rdi
    
    /* Row 7 */
    vmovupd %ymm17, (%rdi)
    vmovupd %ymm18, 32(%rdi)
    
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

