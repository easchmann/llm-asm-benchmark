# mvt.s - Matrix-Vector Transpose multiplication
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V AMD64 ABI, AT&T syntax, AVX2 (no AVX-512)

.section .text
.align 16
.globl mvt
.type mvt, @function

mvt:
    # Arguments:
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A (base pointer, will become current row pointer)

    # Registers used:
    #   r10 = i (row index)
    #   r11 = j (column index)
    #   rax = n_vec = n & -4  (number of columns processed in vector loop)

    # Compute n_vec = n & -4
    mov     rax, rdi
    and     rax, -4

    # Initialize i = 0
    xor     r10, r10

    # r9 already holds A (current row pointer)

.L_outer_loop:
    # Check if i >= n
    cmp     r10, rdi
    jge     .L_done

    # Clear accumulator for x1[i] (ymm2)
    vxorpd  ymm2, ymm2, ymm2

    # Load y_2[i] and broadcast to ymm3
    vmovsd  xmm3, [r8 + r10*8]          # y_2[i]
    vbroadcastsd ymm3, xmm3             # ymm3 = {y_2[i], y_2[i], y_2[i], y_2[i]}
    # Keep scalar copy in xmm4 for tail loop
    vmovapd xmm4, xmm3

    # Initialize j = 0
    xor     r11, r11

    # Vector loop: process 4 columns at a time
.L_vec_loop:
    cmp     r11, rax
    jge     .L_vec_done

    # Load 4 elements from A[i][j] (row-major)
    vmovupd ymm5, [r9 + r11*8]

    # Load 4 elements from y_1[j]
    vmovupd ymm0, [rcx + r11*8]

    # ymm5 = A * y_1
    vmulpd  ymm5, ymm5, ymm0
    # Accumulate into ymm2 (x1[i] dot product)
    vaddpd  ymm2, ymm2, ymm5

    # Reload A for x2 update (ymm5 was overwritten)
    vmovupd ymm5, [r9 + r11*8]
    # ymm5 = A * y_2[i]
    vmulpd  ymm5, ymm5, ymm3

    # Load x2[j:j+3], add, store back
    vmovupd ymm0, [rdx + r11*8]
    vaddpd  ymm0, ymm0, ymm5
    vmovupd [rdx + r11*8], ymm0

    add     r11, 4
    jmp     .L_vec_loop

.L_vec_done:
    # Reduce ymm2 (4 lanes) to scalar in xmm2
    vextractf128 xmm5, ymm2, 1
    vaddpd  xmm2, xmm2, xmm5            # xmm2 = [sum0+sum2, sum1+sum3]
    vhaddpd xmm2, xmm2, xmm2            # xmm2 = [sum0+sum1+sum2+sum3, ...]
    vhaddpd xmm2, xmm2, xmm2            # xmm2[0] = total sum of 4 lanes

    # Scalar tail loop: j from n_vec to n-1
.L_scalar_loop:
    cmp     r11, rdi
    jge     .L_scalar_done

    # Load A[i][j]
    vmovsd  xmm5, [r9 + r11*8]
    # Multiply by y_1[j] and accumulate into xmm2
    vmulsd  xmm0, xmm5, [rcx + r11*8]
    vaddsd  xmm2, xmm2, xmm0

    # Update x2[j] += A[i][j] * y_2[i]
    vmulsd  xmm5, xmm5, xmm4            # xmm4 = y_2[i]
    vaddsd  xmm0, [rdx + r11*8], xmm5
    vmovsd  [rdx + r11*8], xmm0

    inc     r11
    jmp     .L_scalar_loop

.L_scalar_done:
    # Add accumulated sum to x1[i]
    vaddsd  xmm0, [rsi + r10*8], xmm2
    vmovsd  [rsi + r10*8], xmm0

    # Advance row pointer: r9 += 8 * n
    lea     r9, [r9 + rdi*8]

    # Next row
    inc     r10
    jmp     .L_outer_loop

.L_done:
    vzeroupper
    ret

.size mvt, .-mvt
