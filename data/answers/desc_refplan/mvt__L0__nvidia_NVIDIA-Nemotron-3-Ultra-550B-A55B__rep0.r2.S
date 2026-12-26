.globl mvt
.type mvt, @function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    /* rax = n & -4 (vector loop limit in elements) */
    movq    %rdi, %rax
    andq    $-4, %rax                /* round down to multiple of 4 */

    /* r10 = row index i */
    xorq    %r10, %r10

.row_loop:
    /* broadcast y_2[i] to ymm3, also keep in xmm3 for scalar part */
    vmovsd  (%r8, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* ymm2 = 0 for dot product accumulation */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* r11 = column index j (elements) for vector loop */
    xorq    %r11, %r11

.vector_loop:
    cmpq    %rax, %r11
    jge     .vector_done

    /* load 4 doubles from A row */
    vmovupd (%r9, %r11, 8), %ymm4
    /* load 4 doubles from y_1 */
    vmovupd (%rcx, %r11, 8), %ymm5
    /* ymm5 = A * y_1 */
    vmulpd  %ymm4, %ymm5, %ymm5
    /* ymm2 += ymm5 */
    vaddpd  %ymm5, %ymm2, %ymm2

    /* load 4 doubles from x2 */
    vmovupd (%rdx, %r11, 8), %ymm5
    /* ymm4 = A * y_2[i] (broadcast) */
    vmulpd  %ymm4, %ymm3, %ymm4
    /* ymm5 += ymm4 */
    vaddpd  %ymm4, %ymm5, %ymm5
    /* store back to x2 */
    vmovupd %ymm5, (%rdx, %r11, 8)

    addq    $4, %r11
    jmp     .vector_loop

.vector_done:
    /* reduce ymm2 to scalar in xmm0 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovapd %xmm2, %xmm0            /* xmm0 = sum of row i * y_1 */

    /* scalar loop for remaining columns */
    movq    %rax, %r11              /* start at first non-vector column */

.scalar_loop:
    cmpq    %rdi, %r11
    jge     .scalar_done

    /* load A[i][j] */
    vmovsd  (%r9, %r11, 8), %xmm4
    /* load y_1[j] */
    vmovsd  (%rcx, %r11, 8), %xmm5
    /* xmm0 += xmm4 * xmm5 */
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    /* x2[j] += A[i][j] * y_2[i] */
    vmovsd  (%r9, %r11, 8), %xmm4    /* reload A[i][j] */
    vmulsd  %xmm3, %xmm4, %xmm4      /* * y_2[i] */
    vaddsd  (%rdx, %r11, 8), %xmm4, %xmm5
    vmovsd  %xmm5, (%rdx, %r11, 8)

    incq    %r11
    jmp     .scalar_loop

.scalar_done:
    /* x1[i] += xmm0 */
    vaddsd  (%rsi, %r10, 8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi, %r10, 8)

    /* advance to next row: r9 += 8*n */
    leaq    (%r9, %rdi, 8), %r9
    incq    %r10
    cmpq    %rdi, %r10
    jl      .row_loop

    vzeroupper
    ret
.size mvt, .-mvt
