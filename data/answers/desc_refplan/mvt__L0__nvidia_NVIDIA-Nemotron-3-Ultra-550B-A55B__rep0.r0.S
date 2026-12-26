.globl mvt
.type mvt, @function
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    /* rax = n & -4 (vector loop limit in elements) */
    mov     rax, rdi
    and     rax, -4                /* round down to multiple of 4 */

    /* r10 = row index i */
    xor     r10, r10

.row_loop:
    /* broadcast y_2[i] to ymm3, also keep in xmm3 for scalar part */
    vmovsd  xmm3, [r8 + r10*8]
    vbroadcastsd ymm3, xmm3

    /* ymm2 = 0 for dot product accumulation */
    vxorpd  ymm2, ymm2, ymm2

    /* r11 = column index j (elements) for vector loop */
    xor     r11, r11

.vector_loop:
    cmp     r11, rax
    jge     .vector_done

    /* load 4 doubles from A row */
    vmovupd ymm4, [r9 + r11*8]
    /* load 4 doubles from y_1 */
    vmovupd ymm5, [rcx + r11*8]
    /* ymm2 += ymm4 * ymm5 */
    vfmadd231pd ymm2, ymm4, ymm5

    /* load 4 doubles from x2 */
    vmovupd ymm5, [rdx + r11*8]
    /* ymm5 += ymm4 * ymm3 (y_2[i] broadcast) */
    vfmadd231pd ymm5, ymm4, ymm3
    /* store back to x2 */
    vmovupd [rdx + r11*8], ymm5

    add     r11, 4
    jmp     .vector_loop

.vector_done:
    /* reduce ymm2 to scalar in xmm0 */
    vhaddpd ymm2, ymm2, ymm2
    vextractf128 xmm1, ymm2, 1
    vaddpd  xmm2, xmm2, xmm1
    vhaddpd xmm2, xmm2, xmm2
    vmovapd xmm0, xmm2            /* xmm0 = sum of row i * y_1 */

    /* scalar loop for remaining columns */
    mov     r11, rax              /* start at first non-vector column */

.scalar_loop:
    cmp     r11, rdi
    jge     .scalar_done

    /* load A[i][j] */
    vmovsd  xmm4, [r9 + r11*8]
    /* load y_1[j] */
    vmovsd  xmm5, [rcx + r11*8]
    /* xmm0 += xmm4 * xmm5 */
    vmulsd  xmm4, xmm4, xmm5
    vaddsd  xmm0, xmm0, xmm4

    /* x2[j] += A[i][j] * y_2[i] */
    vmovsd  xmm4, [r9 + r11*8]    /* reload A[i][j] */
    vmulsd  xmm4, xmm4, xmm3      /* * y_2[i] */
    vaddsd  xmm5, [rdx + r11*8], xmm4
    vmovsd  [rdx + r11*8], xmm5

    inc     r11
    jmp     .scalar_loop

.scalar_done:
    /* x1[i] += xmm0 */
    vaddsd  xmm1, [rsi + r10*8], xmm0
    vmovsd  [rsi + r10*8], xmm1

    /* advance to next row: r9 += 8*n */
    lea     r9, [r9 + rdi*8]
    inc     r10
    cmp     r10, rdi
    jl      .row_loop

    vzeroupper
    ret
.size mvt, .-mvt
