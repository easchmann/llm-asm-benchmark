// gemm.S
// void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
// Computes C = alpha * A * B + beta * C
// Row-major layout. ni, nj, nk >= 1.

// Register allocation:
//   rdi : ni
//   rsi : nj
//   rdx : nk
//   xmm0: alpha
//   xmm1: beta
//   rcx : C
//   r8  : A
//   r9  : B

.globl gemm
.text
.p2align 4
gemm:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Save arguments to callee-saved registers / stack
    movq    %rdi, %r15        // r15 = ni
    movq    %rsi, %r14        // r14 = nj
    movq    %rdx, %r13        // r13 = nk
    movq    %rcx, %rbx        // rbx = C
    movq    %r8,  %rbp        // rbp = A
    movq    %r9,  %r12        // r12 = B

    // Broadcast scalars
    vbroadcastsd %xmm0, %ymm11  // ymm11 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm12  // ymm12 = [beta, beta, beta, beta]

    xorq    %rdi, %rdi          // i = 0

.Li_loop:
    cmpq    %r15, %rdi
    jge     .Li_done

    // Detect beta == 0.0
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne     .Lbeta_nonzero
    // Fall through to zero-band path

// -------- Main loop: beta == 0 path (initialize C to zero) --------
.Lbeta_zero:
    xorq    %rsi, %rsi          // j = 0

.Lj_loop_zero:
    cmpq    %r14, %rsi
    jge     .Li_inc_zero

    // -- Compute C[i][j] for 4 elements of j (if possible) --
    movq    %r14, %rax
    subq    %rsi, %rax          // rax = nj - j
    cmpq    $4, %rax
    jl      .Lzero_scalar       // Fewer than 4 remaining

    // Load B[block: (nk x 4)] for j..j+3
    // We'll compute a 1x4 kernel: ymm0 = A[i,:]*B[:,j..j+3]
    // Smashing B column-by-column: for k = 0..nk-1:
    //   load B[k*nj + j], B[k*nj + j+1], B[k*nj + j+2], B[k*nj + j+3]
    //   broadcast A[i*nk + k]
    //   accumulate
    vpxor   %ymm0, %ymm0, %ymm0   // acc = 0

    movq    %r13, %r8            // k = nk  (we'll decrement)
    movq    %rbp, %r9            // A_row = &A[i*nk]
    movq    %r12, %rcx           // R11 will be B base, use rcx to compute

    // Compute &B[k*nj + j]; use rax as B_ptr, increment along nk
    // B_ptr initial = &B[0*nj + j] = B + j*8
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %r12, %rax           // rax = &B[0][j]

    xorq    %r8, %r8             // k = 0

.Lk_loop_zero_v4:
    cmpq    %r13, %r8
    jge     .Lk_v4_done_zero

    vbroadcastsd (%r9), %ymm1      // ymm1 = [A[i][k], ...]
    vmovupd (%rax), %xmm3          // load 4 doubles from B[k][j..j+3]
    vmulpd  %ymm3, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $8, %r9                // A_ptr++
    // B_ptr += nj
    leaq    (%rax, %r14, 8), %rax
    incq    %r8
    jmp     .Lk_loop_zero_v4
.Lk_v4_done_zero:

    // Multiply by alpha
    vmulpd  %ymm11, %ymm0, %ymm0

    // Store to C[i][j..j+3]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax            // rax = &C[i][j]
    vmovupd %xmm0, (%rax)

    addq    $4, %rsi
    jmp     .Lj_loop_zero

.Lzero_scalar:
    // Scalar path for beta==0, last 1..3 columns
    cmpq    %r14, %rsi
    jge     .Li_inc_zero

    vpxor   %ymm0, %ymm0, %ymm0   // acc = 0

    // A_ptr = &A[i*nk]
    movq    %rdi, %r8
    imulq   %r13, %r8
    shlq    $3, %r8
    addq    %rbp, %r8             // r8 = &A[i][0]
    // B_ptr = &B[0][j]
    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r12, %r9             // r9 = &B[0][j]

    xorq    %rcx, %rcx            // k

.Lk_loop_zero_scalar:
    cmpq    %r13, %rcx
    jge     .Lk_scalar_done_zero

    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    addq    $8, %r8
    leaq    (%r9, %r14, 8), %r9
    incq    %rcx
    jmp     .Lk_loop_zero_scalar
.Lk_scalar_done_zero:

    vmulsd  %xmm11, %xmm0, %xmm0  // alpha * acc

    // Store C[i][j]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax
    vmovsd  %xmm0, (%rax)

    incq    %rsi
    jmp     .Lzero_scalar

.Li_inc_zero:
    incq    %rdi
    jmp     .Li_loop

// -------- Main loop: beta != 0 path --------
.Lbeta_nonzero:
    xorq    %rsi, %rsi           // j = 0

.Lj_loop:
    cmpq    %r14, %rsi
    jge     .Li_inc

    movq    %r14, %rax
    subq    %rsi, %rax           // rax = nj - j
    cmpq    $4, %rax
    jl      .Lbeta_scalar

    // Reset accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    // A_ptr = &A[i][0], B_ptr = &B[0][j]
    movq    %rdi, %r8
    imulq   %r13, %r8
    shlq    $3, %r8
    addq    %rbp, %r8
    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r12, %r9

    xorq    %rcx, %rcx

.Lk_loop_v4:
    cmpq    %r13, %rcx
    jge     .Lk_v4_done

    vbroadcastsd (%r8), %ymm1
    vmovupd (%r9), %xmm3
    vmulpd  %ymm3, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $8, %r8
    leaq    (%r9, %r14, 8), %r9
    incq    %rcx
    jmp     .Lk_loop_v4

.Lk_v4_done:
    // C_ptr = &C[i][j]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    vmulpd  %ymm11, %ymm0, %ymm0  // alpha * acc
    vmovupd (%rax), %xmm2            // load C[i][j..j+3]
    vmulpd  %ymm12, %ymm2, %ymm2    // beta * C
    vaddpd  %ymm0, %ymm2, %ymm0
    vmovupd %xmm0, (%rax)

    addq    $4, %rsi
    jmp     .Lj_loop

.Lbeta_scalar:
    cmpq    %r14, %rsi
    jge     .Li_inc

    // Scalar path
    vpxor   %ymm0, %ymm0, %ymm0

    // A_ptr = &A[i][0]
    movq    %rdi, %r8
    imulq   %r13, %r8
    shlq    $3, %r8
    addq    %rbp, %r8
    // B_ptr = &B[0][j]
    movq    %rsi, %r9
    shlq    $3, %r9
    addq    %r12, %r9

    xorq    %rcx, %rcx

.Lk_loop_scalar:
    cmpq    %r13, %rcx
    jge     .Lk_scalar_done

    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    addq    $8, %r8
    leaq    (%r9, %r14, 8), %r9
    incq    %rcx
    jmp     .Lk_loop_scalar

.Lk_scalar_done:
    // C_ptr = &C[i][j]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    vmulsd  %xmm11, %xmm0, %xmm0  // alpha * acc
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2  // beta * C
    vaddsd  %xmm0, %xmm2, %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %rsi
    jmp     .Lbeta_scalar

.Li_inc:
    incq    %rdi
    jmp     .Li_loop

.Li_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
