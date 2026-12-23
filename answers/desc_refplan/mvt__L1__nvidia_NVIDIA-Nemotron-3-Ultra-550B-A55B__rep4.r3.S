/* mvt.S - Matrix-Vector Transpose kernel */
/* System V AMD64 ABI: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A */

.section .text
.align 16
.globl mvt
.type mvt, @function
mvt:
    /* ------------------------------------------------------------
     * Prologue: compute row stride (8*n) and vector loop limit (n&-4)
     * Store row stride on stack (8 bytes) for later use.
     * ------------------------------------------------------------ */
    movq    %rdi, %rax            # rax = n
    shlq    $3, %rax              # rax = 8*n (row stride in bytes)
    pushq   %rax                  # save row stride on stack

    movq    %rdi, %rax            # rax = n
    andq    $-4, %rax             # rax = n & -4  (vector loop limit)

    xorq    %r10, %r10            # r10 = i = 0
    /* r9 already holds base pointer of A (current row pointer) */
    /* rsi = x1, rdx = x2, rcx = y_1, r8 = y_2 */

    /* ------------------------------------------------------------
     * Outer loop over rows i = 0 .. n-1
     * ------------------------------------------------------------ */
.row_loop:
    /* Broadcast y_2[i] into ymm3 (vector) and save scalar copy in xmm7 */
    vmovsd  (%r8,%r10,8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovq   %xmm3, %xmm7          # scalar copy of y_2[i] for tail loop (xmm7 preserved)

    /* Clear accumulator for x1[i] dot product */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* --------------------------------------------------------
     * Vectorised inner loop: j = 0 .. (n&-4)-1, step 4
     * -------------------------------------------------------- */
    xorq    %r11, %r11            # r11 = j = 0
    jmp     .vec_check

.vec_loop:
    /* Load 4 doubles from A[i][j..j+3] */
    vmovupd (%r9,%r11,8), %ymm4
    /* Load 4 doubles from y_1[j..j+3] */
    vmovupd (%rcx,%r11,8), %ymm5

    /* ymm2 += ymm4 * ymm5  (dot product for x1[i]) */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* Update x2[j..j+3] += A[i][j..j+3] * y_2[i] */
    vmovupd (%rdx,%r11,8), %ymm0      # load x2 segment
    vmulpd  %ymm4, %ymm3, %ymm1       # ymm1 = A * y_2[i]
    vaddpd  %ymm1, %ymm0, %ymm0       # ymm0 += ymm1
    vmovupd %ymm0, (%rdx,%r11,8)      # store back to x2

    addq    $4, %r11                  # j += 4

.vec_check:
    cmpq    %rax, %r11                # compare j with vector limit
    jl      .vec_loop

    /* --------------------------------------------------------
     * Reduce ymm2 (4 partial sums) to scalar in xmm1
     * -------------------------------------------------------- */
    vextractf128 $1, %ymm2, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm2, %xmm2       # add low + high -> 2 sums
    vhaddpd %xmm2, %xmm2, %xmm2       # horizontal add -> total sum in both lanes
    vmovq   %xmm2, %xmm1              # xmm1 = vector part of dot product

    /* --------------------------------------------------------
     * Scalar tail loop: j = (n&-4) .. n-1
     * -------------------------------------------------------- */
    jmp     .scalar_check

.scalar_loop:
    /* Load A[i][j] and y_1[j] */
    vmovsd  (%r9,%r11,8), %xmm5       # xmm5 = A[i][j]
    vmovsd  (%rcx,%r11,8), %xmm6       # xmm6 = y_1[j]
    vmulsd  %xmm5, %xmm6, %xmm6        # xmm6 = A * y_1
    vaddsd  %xmm6, %xmm1, %xmm1        # accumulate dot product

    /* Update x2[j] += A[i][j] * y_2[i] (y_2[i] in xmm7) */
    vmovsd  (%rdx,%r11,8), %xmm0       # load x2[j]
    vmulsd  %xmm5, %xmm7, %xmm5        # xmm5 = A * y_2[i]
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r11,8)       # store back to x2

    addq    $1, %r11                   # j += 1

.scalar_check:
    cmpq    %rdi, %r11                 # compare j with n
    jl      .scalar_loop

    /* --------------------------------------------------------
     * Add accumulated dot product to x1[i]
     * -------------------------------------------------------- */
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    /* --------------------------------------------------------
     * Advance to next row
     * -------------------------------------------------------- */
    incq    %r10                       # i += 1
    addq    (%rsp), %r9                # row pointer += row_stride (8*n)
    cmpq    %rdi, %r10                 # compare i with n
    jl      .row_loop

    /* --------------------------------------------------------
     * Epilogue
     * -------------------------------------------------------- */
    addq    $8, %rsp                   # discard saved row stride
    vzeroupper
    ret

.size mvt, .-mvt
