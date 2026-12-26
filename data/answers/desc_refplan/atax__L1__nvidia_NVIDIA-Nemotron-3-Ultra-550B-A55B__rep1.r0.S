.section .text
.globl atax
.type atax, @function
atax:
    /* 
     * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
     * r10 = loop index j, r11 = n_vec = n & -4
     * ymm0 = zero, ymm1 = dot product vector accumulator
     * ymm2, ymm3 = temporaries, ymm5 = broadcasted tmp[i]
     * xmm4 = scalar accumulator for dot product
     */

    /* compute n_vec = n & -4 */
    movq    %rsi, %r11
    andq    $-4, %r11

    /* clear y to zero */
    vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    xorq    %r10, %r10                   # j = 0
.L_clear_y_vec:
    cmpq    %r11, %r10
    jae     .L_clear_y_scalar
    vmovupd %ymm0, (%r8,%r10,8)          # store 4 zeros
    addq    $4, %r10
    jmp     .L_clear_y_vec
.L_clear_y_scalar:
    cmpq    %rsi, %r10
    jae     .L_clear_y_done
    vmovsd  %xmm0, (%r8,%r10,8)          # store 1 zero
    incq    %r10
    jmp     .L_clear_y_scalar
.L_clear_y_done:

    /* main row loop */
.L_row_loop:
    testq   %rdi, %rdi
    jz      .L_done

    /* dot product: tmp[i] = sum_j A[i][j] * x[j] */
    vxorpd  %ymm1, %ymm1, %ymm1          # vector accumulator = 0
    vxorpd  %xmm4, %xmm4, %xmm4          # scalar accumulator = 0
    xorq    %r10, %r10                   # j = 0

    /* vector part (4 doubles per iteration) */
.L_dot_vec:
    cmpq    %r11, %r10
    jae     .L_dot_scalar
    vmovupd (%rdx,%r10,8), %ymm2         # load A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm3         # load x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2          # ymm2 = A * x
    vaddpd  %ymm2, %ymm1, %ymm1          # accumulate
    addq    $4, %r10
    jmp     .L_dot_vec

    /* scalar part (remaining 0..3 columns) */
.L_dot_scalar:
    cmpq    %rsi, %r10
    jae     .L_dot_reduce
    vmovsd  (%rdx,%r10,8), %xmm2         # load A[i][j]
    vmovsd  (%rcx,%r10,8), %xmm3         # load x[j]
    vmulsd  %xmm3, %xmm2, %xmm2          # xmm2 = A * x
    vaddsd  %xmm2, %xmm4, %xmm4          # scalar accumulate
    incq    %r10
    jmp     .L_dot_scalar

    /* reduce vector accumulator to scalar and add to xmm4 */
.L_dot_reduce:
    vextractf128 $1, %ymm1, %xmm2        # upper half of ymm1
    vaddpd  %xmm2, %xmm1, %xmm1          # add upper to lower -> two sums
    vshufpd $1, %xmm1, %xmm1, %xmm2      # swap the two doubles
    vaddsd  %xmm2, %xmm1, %xmm1          # xmm1[0] = sum of all four lanes
    vaddsd  %xmm1, %xmm4, %xmm4          # add to scalar accumulator

    /* store tmp[i] */
    vmovsd  %xmm4, (%r9)

    /* broadcast tmp[i] for y update */
    vbroadcastsd %xmm4, %ymm5            # ymm5 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    /* update y: y[j] += A[i][j] * tmp[i] */
    xorq    %r10, %r10                   # j = 0
.L_update_y_vec:
    cmpq    %r11, %r10
    jae     .L_update_y_scalar
    vmovupd (%rdx,%r10,8), %ymm2         # load A[i][j..j+3]
    vmulpd  %ymm5, %ymm2, %ymm2          # multiply by tmp[i]
    vmovupd (%r8,%r10,8), %ymm3          # load y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3          # add
    vmovupd %ymm3, (%r8,%r10,8)          # store back
    addq    $4, %r10
    jmp     .L_update_y_vec
.L_update_y_scalar:
    cmpq    %rsi, %r10
    jae     .L_update_y_done
    vmovsd  (%rdx,%r10,8), %xmm2         # load A[i][j]
    vmulsd  %xmm4, %xmm2, %xmm2          # multiply by tmp[i]
    vaddsd  (%r8,%r10,8), %xmm2, %xmm3   # y[j] + product
    vmovsd  %xmm3, (%r8,%r10,8)          # store y[j]
    incq    %r10
    jmp     .L_update_y_scalar
.L_update_y_done:

    /* advance to next row */
    leaq    (%rdx,%rsi,8), %rdx          # rdx += n*8 (next row)
    addq    $8, %r9                      # tmp++
    decq    %rdi
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret

.size atax, .-atax
