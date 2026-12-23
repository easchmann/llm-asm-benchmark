.text
.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    xor     r10, r10            # i = 0
    mov     rax, rdi
    and     rax, -4             # rax = n & -4 (vector loop limit)

.row_loop:
    cmp     r10, rdi
    jge     .done

    vxorpd  ymm2, ymm2, ymm2    # sumA = 0
    vxorpd  ymm3, ymm3, ymm3    # sumB = 0

    xor     r11, r11            # j = 0
.vec_loop:
    cmp     r11, rax
    jge     .vec_done

    vmovupd ymm4, [r8 + r11*8]      # load x[j..j+3]
    vmovupd ymm5, [rsi + r11*8]     # load A[i][j..j+3]
    vmovupd ymm6, [rdx + r11*8]     # load B[i][j..j+3]

    vmulpd  ymm5, ymm5, ymm4        # A * x
    vmulpd  ymm6, ymm6, ymm4        # B * x

    vaddpd  ymm2, ymm2, ymm5        # sumA +=
    vaddpd  ymm3, ymm3, ymm6        # sumB +=

    add     r11, 4
    jmp     .vec_loop
.vec_done:

    # Reduce ymm2 (sumA) to scalar in xmm2
    vextractf128 xmm4, ymm2, 1
    vaddpd       xmm2, xmm2, xmm4
    vhaddpd      xmm2, xmm2, xmm2

    # Reduce ymm3 (sumB) to scalar in xmm3
    vextractf128 xmm4, ymm3, 1
    vaddpd       xmm3, xmm3, xmm4
    vhaddpd      xmm3, xmm3, xmm3

.scalar_loop:
    cmp     r11, rdi
    jge     .scalar_done

    vmovsd  xmm4, [r8 + r11*8]      # x[j]
    vmovsd  xmm5, [rsi + r11*8]     # A[i][j]
    vmovsd  xmm6, [rdx + r11*8]     # B[i][j]

    vmulsd  xmm5, xmm5, xmm4
    vmulsd  xmm6, xmm6, xmm4

    vaddsd  xmm2, xmm2, xmm5        # sumA +=
    vaddsd  xmm3, xmm3, xmm6        # sumB +=

    inc     r11
    jmp     .scalar_loop
.scalar_done:

    vmovsd  [rcx + r10*8], xmm2     # tmp[i] = sumA

    vmulsd  xmm4, xmm0, xmm2        # alpha * sumA
    vmulsd  xmm5, xmm1, xmm3        # beta  * sumB
    vaddsd  xmm4, xmm4, xmm5
    vmovsd  [r9 + r10*8], xmm4      # y[i] = alpha*sumA + beta*sumB

    inc     r10
    lea     rsi, [rsi + rdi*8]      # advance A to next row
    lea     rdx, [rdx + rdi*8]      # advance B to next row

    jmp     .row_loop

.done:
    vzeroupper
    ret

.size gesummv, .-gesummv
