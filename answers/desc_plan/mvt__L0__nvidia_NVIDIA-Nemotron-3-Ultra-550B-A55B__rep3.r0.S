/* mvt.S - Matrix-Vector Transpose multiplication
 * Computes:
 *   for i=0..n-1: x1[i] += sum_j A[i*n+j] * y_1[j]
 *   for i=0..n-1: x2[i] += sum_j A[j*n+i] * y_2[j]
 * System V AMD64 ABI, AVX2/FMA.
 */

.text
.global mvt
.type   mvt, @function

mvt:
    /* ---- Prologue: save callee-saved registers ---- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---- Save arguments ---- */
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # x1
    movq    %rdx, %r13        # x2
    movq    %rcx, %r14        # y_1
    movq    %r8,  %r15        # y_2
    movq    %r9,  %rbp        # A

    /* ---- Row stride in bytes: n8 = n * 8 ---- */
    leaq    (%rbx,%rbx,3), %r8        # n * 8

    /* ============================================================
     * First loop: x1 += A * y_1   (row-wise access of A)
     * ============================================================ */
    /* Precompute bounds for y_1 */
    movq    %rbx, %r11
    andq    $-4, %r11                 # n & ~3
    leaq    (%r14,%r11,8), %r11       # vec_end_y1 = y_1 + (n&~3)*8
    leaq    (%r14,%rbx,8), %rsi       # end_ptr_y1 = y_1 + n*8

    movq    %rbp, %r9                 # row_ptr = A
    xorq    %rcx, %rcx                # i = 0

.Louter1:
    movq    %r14, %r10                # y1_ptr = y_1
    vxorpd  %ymm0, %ymm0, %ymm0       # clear vector accumulator

.Lvec1:
    cmpq    %r11, %r10
    jae     .Lreduce1                 # if y1_ptr >= vec_end_y1, reduce
    vmovupd (%r9), %ymm1              # load 4 doubles from A row
    vmovupd (%r10), %ymm2             # load 4 doubles from y_1
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = A * y_1
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $32, %r9                  # row_ptr += 32
    addq    $32, %r10                 # y1_ptr += 32
    jmp     .Lvec1

.Lreduce1:
    /* Horizontal reduction of ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0  # sum in low 64 bits of xmm0

.Lrem1:
    cmpq    %rsi, %r10
    jae     .Lstore1                  # if y1_ptr >= end_ptr_y1, store
    vmovsd  (%r9), %xmm1              # load A scalar
    vmovsd  (%r10), %xmm2             # load y_1 scalar
    vmulsd  %xmm2, %xmm1, %xmm1       # multiply
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    addq    $8, %r9
    addq    $8, %r10
    jmp     .Lrem1

.Lstore1:
    /* Add to x1[i] and store */
    vaddsd  (%r12,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rcx,8)

    /* row_ptr already points to next row (advanced by n*8) */
    incq    %rcx
    cmpq    %rbx, %rcx
    jne     .Louter1

    /* ============================================================
     * Second loop: x2 += A^T * y_2   (column-wise access of A)
     * ============================================================ */
    /* Precompute bounds for x2 */
    movq    %rbx, %r11
    andq    $-4, %r11
    leaq    (%r13,%r11,8), %r11       # vec_end_x2 = x2 + (n&~3)*8
    leaq    (%r13,%rbx,8), %rsi       # end_ptr_x2 = x2 + n*8

    movq    %rbp, %r9                 # row_ptr = A
    xorq    %rcx, %rcx                # j = 0

.Louter2:
    /* Broadcast y_2[j] to YMM1 */
    vmovsd  (%r15,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq    %r13, %r10                # x2_ptr = x2
    movq    %r9, %rdx                 # a_ptr = row_ptr

.Lvec2:
    cmpq    %r11, %r10
    jae     .Lrem2
    vmovupd (%r10), %ymm2             # load x2[i:i+3]
    vmovupd (%rdx), %ymm3             # load A[j][i:i+3]
    vfmadd231pd %ymm1, %ymm3, %ymm2   # ymm2 = ymm2 + ymm1 * ymm3
    vmovupd %ymm2, (%r10)             # store back
    addq    $32, %r10
    addq    $32, %rdx
    jmp     .Lvec2

.Lrem2:
    cmpq    %rsi, %r10
    jae     .Lnext_row
    vmovsd  (%r10), %xmm2             # load x2[i]
    vmovsd  (%rdx), %xmm3             # load A[j][i]
    vmulsd  %xmm1, %xmm3, %xmm3       # xmm3 = y_2[j] * A[j][i]
    vaddsd  %xmm3, %xmm2, %xmm2       # xmm2 = x2[i] + ...
    vmovsd  %xmm2, (%r10)             # store
    addq    $8, %r10
    addq    $8, %rdx
    jmp     .Lrem2

.Lnext_row:
    addq    %r8, %r9                  # row_ptr += n8 (next row)
    incq    %rcx
    cmpq    %rbx, %rcx
    jne     .Louter2

    /* ---- Epilogue: restore callee-saved registers ---- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
