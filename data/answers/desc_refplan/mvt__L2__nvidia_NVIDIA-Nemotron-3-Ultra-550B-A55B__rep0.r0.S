.global mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # r10 = i (row index), r11 = j / row stride, rax = vector limit (n & -4)
    # ymm2 = dot-product accumulator (4 lanes)
    # ymm3 = broadcast y_2[i]
    # ymm4, ymm5, ymm0, ymm1 = temporaries

    mov     r11, rdi            # r11 = n
    shl     r11, 3              # r11 = row stride = n*8
    xor     r10, r10            # i = 0

.outer_loop:
    cmp     r10, rdi
    jge     .done

    # clear accumulator for x1[i]
    vxorpd  ymm2, ymm2, ymm2

    # broadcast y_2[i] into ymm3
    vmovsd  xmm3, [r8 + r10*8]
    vbroadcastsd ymm3, xmm3

    # vector limit = n & -4
    mov     rax, rdi
    and     rax, -4
    xor     r11, r11            # j = 0

.vector_loop:
    cmp     r11, rax
    jge     .scalar_loop

    # load 4 elements of A row
    vmovupd ymm4, [r9 + r11*8]
    # load 4 elements of y_1
    vmovupd ymm5, [rcx + r11*8]

    # ymm2 += ymm4 * ymm5
    vmulpd  ymm5, ymm4, ymm5
    vaddpd  ymm2, ymm2, ymm5

    # x2[j:j+3] += ymm4 * ymm3
    vmulpd  ymm0, ymm4, ymm3
    vmovupd ymm1, [rdx + r11*8]
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [rdx + r11*8], ymm1

    add     r11, 4
    jmp     .vector_loop

.scalar_loop:
    # reduce ymm2 to scalar in xmm2
    vhaddpd ymm2, ymm2, ymm2
    vhaddpd ymm2, ymm2, ymm2

    # j starts at vector limit (rax)
    mov     r11, rax
.scalar_loop_body:
    cmp     r11, rdi
    jge     .update_x1

    vmovsd  xmm4, [r9 + r11*8]      # A[i][j]
    vmovsd  xmm5, [rcx + r11*8]      # y_1[j]

    # xmm2 += xmm4 * xmm5
    vmulsd  xmm5, xmm4, xmm5
    vaddsd  xmm2, xmm2, xmm5

    # x2[j] += A[i][j] * y_2[i]
    vmovsd  xmm0, [rdx + r11*8]      # x2[j]
    vmulsd  xmm1, xmm4, xmm3         # A[i][j] * y_2[i] (xmm3 holds y_2[i] broadcast)
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  [rdx + r11*8], xmm0

    inc     r11
    jmp     .scalar_loop_body

.update_x1:
    # x1[i] += xmm2
    vmovsd  xmm0, [rsi + r10*8]
    vaddsd  xmm0, xmm0, xmm2
    vmovsd  [rsi + r10*8], xmm0

    # advance to next row
    inc     r10
    mov     r11, rdi
    shl     r11, 3
    add     r9, r11                 # r9 += row stride
    jmp     .outer_loop

.done:
    vzeroupper
    ret
