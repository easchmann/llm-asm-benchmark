    .file   "mvt.S"
    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    # Arguments (System V):
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A

    # r10 = i (row index)
    xor     r10d, r10d

    # rax = vec_limit = n & -4
    mov     rax, rdi
    and     rax, -4

    # r9 already points to A (row 0 start)
    # Row stride = 8 * n

    .Louter:
    cmp     r10, rdi
    jge     .Ldone

    # Clear ymm2 (accumulator for dot product with y_1)
    vpxor   ymm2, ymm2, ymm2

    # Broadcast y_2[i] into ymm3
    # Address: r8 + r10*8
    mov     r11, r10
    shl     r11, 3
    vmovsd  xmm3, (r8, r11, 1)
    vbroadcastsd ymm3, xmm3

    # r11 = j (column index), start at 0
    xor     r11d, r11d

    # Vector inner loop: process 4 doubles at a time
    .Lvec_inner:
    cmp     r11, rax
    jge     .Lscalar_inner

    # Load A[i][j..j+3]
    mov     r12, r11
    shl     r12, 3
    vmovupd ymm0, (r9, r12, 1)
    # Load y1[j..j+3]
    vmovupd ymm1, (rcx, r12, 1)
    # ymm4 = A * y1
    vmulpd  ymm4, ymm0, ymm1
    # ymm2 += ymm4
    vaddpd  ymm2, ymm2, ymm4

    # Load x2[j..j+3]
    vmovupd ymm5, (rdx, r12, 1)
    # ymm0 = A * y2[i] (ymm3 is broadcast of y2[i])
    vmulpd  ymm0, ymm0, ymm3
    # ymm5 += ymm0
    vaddpd  ymm5, ymm5, ymm0
    # Store x2[j..j+3]
    vmovupd (rdx, r12, 1), ymm5

    # Advance j by 4
    add     r11, 4
    jmp     .Lvec_inner

    .Lscalar_inner:
    # Scalar tail: j < n
    .Lscalar_loop:
    cmp     r11, rdi
    jge     .Lrow_end

    # Load A[i][j]
    mov     r12, r11
    shl     r12, 3
    vmovsd  xmm4, (r9, r12, 1)
    # Load y1[j]
    vmovsd  xmm5, (rcx, r12, 1)
    # Multiply
    vmulsd  xmm4, xmm4, xmm5
    # Add to accumulator (lower 64 bits of xmm2)
    vaddsd  xmm2, xmm2, xmm4

    # x2[j] += A[i][j] * y2[i]
    # xmm0 = A[i][j] * y2[i]
    vmovsd  xmm0, (r9, r12, 1)
    vmulsd  xmm0, xmm0, xmm3
    # Load x2[j]
    vmovsd  xmm1, (rdx, r12, 1)
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  (rdx, r12, 1), xmm1

    add     r11, 1
    jmp     .Lscalar_loop

    .Lrow_end:
    # Reduce ymm2 to scalar
    # Sum the 4 lanes:
    vextractf128 xmm3, ymm2, 1
    vaddpd   xmm2, xmm2, xmm3
    vshufpd  xmm3, xmm2, xmm2, 1
    vaddpd   xmm2, xmm2, xmm3

    # Add to x1[i]
    mov     r12, r10
    shl     r12, 3
    vmovsd  xmm4, (rsi, r12, 1)
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  (rsi, r12, 1), xmm2

    # Advance to next row
    add     r10, 1
    # Advance r9 by 8*n
    mov     r12, rdi
    shl     r12, 3
    add     r9, r12

    jmp     .Louter

    .Ldone:
    vzeroupper
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
