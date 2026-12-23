.section .text
.globl gesummv
.type gesummv, @function
.align 16
gesummv:
    /* rdi = n, xmm0 = alpha, xmm1 = beta
       rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y */

    mov     rax, rdi                # rax = n
    and     rax, -4                 # rax = n & -4 (vector loop limit)
    xor     r10, r10                # r10 = row index i = 0

.row_loop:
    vxorpd  ymm2, ymm2, ymm2        # clear A accumulator
    vxorpd  ymm3, ymm3, ymm3        # clear B accumulator
    xor     r11, r11                # r11 = column index j = 0

.vector_loop:
    cmp     r11, rax
    jge     .vector_done

    vmovupd ymm4, [r8 + 8*r11]      # load x[j..j+3]
    vmovupd ymm5, [rsi + 8*r11]     # load A[i][j..j+3]
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5        # accumulate A row

    vmovupd ymm5, [rdx + 8*r11]     # load B[i][j..j+3]
    vmulpd  ymm5, ymm5, ymm4
    vaddpd  ymm3, ymm3, ymm5        # accumulate B row

    add     r11, 4
    jmp     .vector_loop

.vector_done:
    /* Reduce ymm2 (A sum) to scalar in xmm2 */
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2        # xmm2[0] = sum of 4 lanes

    /* Reduce ymm3 (B sum) to scalar in xmm3 */
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vhaddpd xmm3, xmm3, xmm3        # xmm3[0] = sum of 4 lanes

.scalar_loop:
    cmp     r11, rdi
    jge     .scalar_done

    /* A part */
    movsd   xmm4, [rsi + 8*r11]
    mulsd   xmm4, [r8 + 8*r11]
    addsd   xmm2, xmm4

    /* B part */
    movsd   xmm4, [rdx + 8*r11]
    mulsd   xmm4, [r8 + 8*r11]
    addsd   xmm3, xmm4

    inc     r11
    jmp     .scalar_loop

.scalar_done:
    /* tmp[i] = sumA */
    movsd   [rcx + 8*r10], xmm2

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd   xmm2, xmm0              # xmm2 = alpha * sumA
    mulsd   xmm3, xmm1              # xmm3 = beta * sumB
    addsd   xmm2, xmm3              # xmm2 = alpha*sumA + beta*sumB
    movsd   [r9 + 8*r10], xmm2

    /* Advance to next row */
    lea     rsi, [rsi + rdi*8]      # A += n*8
    lea     rdx, [rdx + rdi*8]      # B += n*8

    inc     r10
    cmp     r10, rdi
    jl      .row_loop

    vzeroupper
    ret

.size gesummv, .-gesummv
