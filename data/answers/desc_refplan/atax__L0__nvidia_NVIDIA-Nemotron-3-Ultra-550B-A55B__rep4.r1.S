.section .text
.globl atax
.type atax, @function
atax:
    /* System V AMD64 calling convention:
       %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp */

    /* %r11 = n rounded down to multiple of 4 */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* ---------- clear y[0..n-1] = 0 ---------- */
    vxorpd  %ymm0, %ymm0, %ymm0       // zero vector
    xorq    %r10, %r10                // j = 0
.Lclear_y_vec:
    cmpq    %r11, %r10
    jae     .Lclear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)
    addq    $4, %r10
    jmp     .Lclear_y_vec
.Lclear_y_scalar:
    cmpq    %rsi, %r10
    jae     .Lrows_loop
    vmovsd  %xmm0, (%r8, %r10, 8)
    incq    %r10
    jmp     .Lclear_y_scalar

    /* ---------- outer loop over rows i = 0..m-1 ---------- */
.Lrows_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    /* ---- dot product: tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm0, %ymm0, %ymm0       // accumulator (4 lanes)
    xorq    %r10, %r10                // j = 0
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_scalar
    vmovupd (%rdx, %r10, 8), %ymm1    // A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm2    // x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1       // ymm1 = A * x
    vaddpd  %ymm1, %ymm0, %ymm0       // accumulator += ymm1
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1       // scalar accumulator
    /* horizontal add of ymm0 into xmm1 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1
.Ldot_scalar_loop:
    cmpq    %rsi, %r10
    jae     .Lstore_tmp
    vmovsd  (%rdx, %r10, 8), %xmm2
    vmovsd  (%rcx, %r10, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r10
    jmp     .Ldot_scalar_loop

.Lstore_tmp:
    vmovsd  %xmm1, (%r9)              // tmp[i] = dot product

    /* ---- y[j] += A[i][j] * tmp[i] for all j ---- */
    vbroadcastsd (%r9), %ymm1         // broadcast tmp[i] to 4 lanes
    xorq    %r10, %r10
.Lupdate_y_vec:
    cmpq    %r11, %r10
    jae     .Lupdate_y_scalar
    vmovupd (%rdx, %r10, 8), %ymm2    // A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2       // ymm2 = A * tmp[i]
    vmovupd (%r8, %r10, 8), %ymm3     // y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3       // ymm3 += ymm2
    vmovupd %ymm3, (%r8, %r10, 8)     // store y
    addq    $4, %r10
    jmp     .Lupdate_y_vec
.Lupdate_y_scalar:
    cmpq    %rsi, %r10
    jae     .Lnext_row
    vmovsd  (%rdx, %r10, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2       // xmm2 = A * tmp[i] (xmm1 low lane holds tmp[i])
    vmovsd  (%r8, %r10, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8, %r10, 8)
    incq    %r10
    jmp     .Lupdate_y_scalar

.Lnext_row:
    leaq    (%rdx, %rsi, 8), %rdx     // rdx += 8*n (advance to next row of A)
    addq    $8, %r9                   // tmp pointer += 8
    decq    %rdi
    jnz     .Lrows_loop

.Ldone:
    vzeroupper
    ret
.size atax, .-atax
