.section .text
.globl gesummv
.type gesummv, @function
.align 16
gesummv:
    /* rdi = n, xmm0 = alpha, xmm1 = beta
       rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y */

    mov     %rdi, %rax                # rax = n
    and     $-4, %rax                 # rax = n & -4 (vector loop limit)
    xor     %r10, %r10                # r10 = row index i = 0

.row_loop:
    vxorpd  %ymm2, %ymm2, %ymm2       # clear A accumulator
    vxorpd  %ymm3, %ymm3, %ymm3       # clear B accumulator
    xor     %r11, %r11                # r11 = column index j = 0

.vector_loop:
    cmp     %rax, %r11
    jge     .vector_done

    vmovupd (%r8, %r11, 8), %ymm4     # load x[j..j+3]
    vmovupd (%rsi, %r11, 8), %ymm5    # load A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2       # accumulate A row

    vmovupd (%rdx, %r11, 8), %ymm5    # load B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3       # accumulate B row

    add     $4, %r11
    jmp     .vector_loop

.vector_done:
    /* Reduce ymm2 (A sum) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2       # xmm2[0] = sum of 4 lanes

    /* Reduce ymm3 (B sum) to scalar in xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3       # xmm3[0] = sum of 4 lanes

.scalar_loop:
    cmp     %rdi, %r11
    jge     .scalar_done

    /* A part */
    movsd   (%rsi, %r11, 8), %xmm4
    mulsd   (%r8, %r11, 8), %xmm4
    addsd   %xmm4, %xmm2

    /* B part */
    movsd   (%rdx, %r11, 8), %xmm4
    mulsd   (%r8, %r11, 8), %xmm4
    addsd   %xmm4, %xmm3

    inc     %r11
    jmp     .scalar_loop

.scalar_done:
    /* tmp[i] = sumA */
    movsd   %xmm2, (%rcx, %r10, 8)

    /* y[i] = alpha * sumA + beta * sumB */
    mulsd   %xmm0, %xmm2              # xmm2 = alpha * sumA
    mulsd   %xmm1, %xmm3              # xmm3 = beta * sumB
    addsd   %xmm3, %xmm2              # xmm2 = alpha*sumA + beta*sumB
    movsd   %xmm2, (%r9, %r10, 8)

    /* Advance to next row */
    leaq    (%rsi, %rdi, 8), %rsi     # A += n*8
    leaq    (%rdx, %rdi, 8), %rdx     # B += n*8

    inc     %r10
    cmp     %rdi, %r10
    jl      .row_loop

    vzeroupper
    ret

.size gesummv, .-gesummv
