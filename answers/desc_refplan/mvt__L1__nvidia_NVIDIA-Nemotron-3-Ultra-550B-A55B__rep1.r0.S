.section .text
.globl mvt
.type mvt, @function
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Compute vector loop limit: rax = n & -4
    mov     rax, rdi
    and     rax, -4               # rax = n & ~3

    # r10 = row index i
    xor     r10, r10

outer_loop:
    cmp     r10, rdi
    jge     done

    # Clear accumulator for dot product (x1)
    vxorpd  ymm2, ymm2, ymm2

    # Broadcast y_2[i] into ymm3
    vbroadcastsd ymm3, [r8 + r10*8]

    # Vector loop over columns j = 0 .. rax-1 step 4
    xor     r11, r11              # j = 0

vector_loop:
    cmp     r11, rax
    jge     vector_done

    # Load A[i][j..j+3] (row pointer r9 + 8*j)
    vmovupd ymm4, [r9 + r11*8]

    # Load y_1[j..j+3]
    vmovupd ymm5, [rcx + r11*8]

    # ymm5 = A * y_1
    vmulpd  ymm5, ymm4, ymm5

    # Accumulate dot product
    vaddpd  ymm2, ymm2, ymm5

    # ymm4 = A * y_2[i] (ymm3 broadcast)
    vmulpd  ymm4, ymm4, ymm3

    # Load x2[j..j+3], add, store
    vmovupd ymm5, [rdx + r11*8]
    vaddpd  ymm5, ymm5, ymm4
    vmovupd [rdx + r11*8], ymm5

    add     r11, 4
    jmp     vector_loop

vector_done:
    # Horizontal reduction of ymm2 to scalar in xmm2
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2      # sum in low 64 bits of xmm2

    # Add to x1[i]
    vaddsd  xmm2, xmm2, [rsi + r10*8]
    vmovsd  [rsi + r10*8], xmm2

    # Scalar loop for remaining columns j = rax .. n-1
    mov     r11, rax
    # xmm3 already holds y_2[i] (low 64 bits of ymm3)
    vxorpd  xmm0, xmm0, xmm0      # tail_sum = 0

scalar_loop:
    cmp     r11, rdi
    jge     scalar_done

    # Load A[i][j]
    vmovsd  xmm4, [r9 + r11*8]
    # Load y_1[j]
    vmovsd  xmm5, [rcx + r11*8]
    # tail_sum += A * y_1
    vmulsd  xmm5, xmm4, xmm5
    vaddsd  xmm0, xmm0, xmm5

    # x2[j] += A * y_2[i]
    vmovsd  xmm5, [rdx + r11*8]
    vmulsd  xmm4, xmm4, xmm3      # xmm4 = A * y_2[i]
    vaddsd  xmm5, xmm5, xmm4
    vmovsd  [rdx + r11*8], xmm5

    inc     r11
    jmp     scalar_loop

scalar_done:
    # Add tail_sum to x1[i]
    vaddsd  xmm0, xmm0, [rsi + r10*8]
    vmovsd  [rsi + r10*8], xmm0

    # Advance row pointer by 8 * n bytes
    lea     r9, [r9 + rdi*8]

    # Next row
    inc     r10
    jmp     outer_loop

done:
    vzeroupper
    ret

.size mvt, .-mvt
