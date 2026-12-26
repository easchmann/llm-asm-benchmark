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

    # Save callee-saved registers we will use: rbx, r12
    push    rbx
    push    r12

    # r12 = vec_limit = n & -4
    mov     r12, rdi
    and     r12, -4

    # rbx = row_stride_bytes = 8 * n
    mov     rbx, rdi
    shl     rbx, 3

    # r11 = i (row index), start at 0
    xor     r11d, r11d

    # r9 already points to A (row 0 start)

    .Louter:
    cmp     r11, rdi
    jge     .Ldone

    # Clear ymm2 (accumulator for dot product with y_1)
    vpxor   ymm2, ymm2, ymm2

    # Broadcast y_2[i] into ymm3
    # Address: r8 + r11*8
    vmovsd  xmm3, 8(r8, r11)
    vbroadcastsd ymm3, xmm3

    # rax = j (column index), start at 0
    xor     rax, rax

    # Vector inner loop: process 4 doubles at a time
    .Lvec_inner:
    cmp     rax, r12
    jge     .Lscalar_inner

    # Load A[i][j..j+3]
    vmovupd ymm0, 8(r9, rax)
    # Load y1[j..j+3]
    vmovupd ymm1, 8(rcx, rax)
    # ymm4 = A * y1
    vmulpd  ymm4, ymm0, ymm1
    # ymm2 += ymm4
    vaddpd  ymm2, ymm2, ymm4

    # Load x2[j..j+3]
    vmovupd ymm5, 8(rdx, rax)
    # ymm0 = A * y2[i] (ymm3 is broadcast of y2[i])
    vmulpd  ymm0, ymm0, ymm3
    # ymm5 += ymm0
    vaddpd  ymm5, ymm5, ymm0
    # Store x2[j..j+3]
    vmovupd 8(rdx, rax), ymm5

    # Advance j by 4
    add     rax, 4
    jmp     .Lvec_inner

    .Lscalar_inner:
    # Scalar tail: j < n
    .Lscalar_loop:
    cmp     rax, rdi
    jge     .Lrow_end

    # Load A[i][j]
    vmovsd  xmm4, 8(r9, rax)
    # Load y1[j]
    vmovsd  xmm5, 8(rcx, rax)
    # Multiply
    vmulsd  xmm4, xmm4, xmm5
    # Add to accumulator (lower 64 bits of xmm2)
    vaddsd  xmm2, xmm2, xmm4

    # x2[j] += A[i][j] * y2[i]
    # xmm0 = A[i][j] * y2[i]
    vmovsd  xmm0, 8(r9, rax)
    vmulsd  xmm0, xmm0, xmm3
    # Load x2[j]
    vmovsd  xmm1, 8(rdx, rax)
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  8(rdx, rax), xmm1

    add     rax, 1
    jmp     .Lscalar_loop

    .Lrow_end:
    # Reduce ymm2 to scalar
    # Sum the 4 lanes:
    # xmm3 = upper 128 bits of ymm2
    vextractf128 xmm3, ymm2, 1
    # Add lower 128 bits (xmm2) to upper (xmm3)
    vaddpd   xmm2, xmm2, xmm3
    # Now xmm2 has two sums in each 128-bit lane
    # Swap: xmm3 = swap halves of xmm2
    vshufpd  xmm3, xmm2, xmm2, 1
    # Add
    vaddpd   xmm2, xmm2, xmm3
    # Now xmm2 has all 4 values added, take lower 64 bits
    vextractf128 xmm3, ymm2, 0
    # Actually, after vaddpd, xmm2 has [sum, sum, sum, sum] in 64-bit lanes
    # We just need the lower 64 bits. Let's extract from ymm2.
    # Wait, vaddpd xmm2, xmm2, xmm3 gives xmm2 with [s0+s2, s1+s3, s0+s2, s1+s3]
    # Then vshufpd swaps to [s1+s3, s0+s2, s1+s3, s0+s2]
    # Then vaddpd gives [s0+s1+s2+s3, s0+s1+s2+s3, s0+s1+s2+s3, s0+s1+s2+s3]
    # So the lower 64 bits of xmm2 is the total sum.
    
    # Add to x1[i]
    vmovsd  xmm4, 8(rsi, r11)
    vaddsd  xmm2, xmm2, xmm4
    vmovsd  8(rsi, r11), xmm2

    # Advance to next row
    add     r11, 1
    add     r9, rbx             # Advance row pointer

    jmp     .Louter

    .Ldone:
    vzeroupper
    pop     r12
    pop     rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
