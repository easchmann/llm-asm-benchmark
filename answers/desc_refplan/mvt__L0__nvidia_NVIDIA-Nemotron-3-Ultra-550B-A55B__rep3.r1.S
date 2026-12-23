# mvt.s - Matrix-Vector Transpose multiplication
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V AMD64 ABI, AT&T syntax, AVX2 (no AVX-512)

.section .text
.align 16
.globl mvt
.type mvt, @function

mvt:
    # Arguments:
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A (base pointer, will become current row pointer)

    # Registers used:
    #   %r10 = i (row index)
    #   %r11 = j (column index)
    #   %rax = n_vec = n & -4  (number of columns processed in vector loop)

    # Compute n_vec = n & -4
    mov     %rdi, %rax
    and     $-4, %rax

    # Initialize i = 0
    xor     %r10, %r10

    # %r9 already holds A (current row pointer)

.L_outer_loop:
    # Check if i >= n
    cmp     %rdi, %r10
    jge     .L_done

    # Clear accumulator for x1[i] (ymm2)
    vxorpd  %ymm2, %ymm2, %ymm2

    # Load y_2[i] and broadcast to ymm3
    vmovsd  (%r8, %r10, 8), %xmm3          # y_2[i]
    vbroadcastsd %xmm3, %ymm3              # ymm3 = {y_2[i], y_2[i], y_2[i], y_2[i]}
    # Keep scalar copy in xmm4 for tail loop
    vmovapd %xmm3, %xmm4

    # Initialize j = 0
    xor     %r11, %r11

    # Vector loop: process 4 columns at a time
.L_vec_loop:
    cmp     %rax, %r11
    jge     .L_vec_done

    # Load 4 elements from A[i][j] (row-major)
    vmovupd (%r9, %r11, 8), %ymm5

    # Load 4 elements from y_1[j]
    vmovupd (%rcx, %r11, 8), %ymm0

    # ymm5 = A * y_1
    vmulpd  %ymm0, %ymm5, %ymm5
    # Accumulate into ymm2 (x1[i] dot product)
    vaddpd  %ymm5, %ymm2, %ymm2

    # Reload A for x2 update (ymm5 was overwritten)
    vmovupd (%r9, %r11, 8), %ymm5
    # ymm5 = A * y_2[i]
    vmulpd  %ymm3, %ymm5, %ymm5

    # Load x2[j:j+3], add, store back
    vmovupd (%rdx, %r11, 8), %ymm0
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx, %r11, 8)

    add     $4, %r11
    jmp     .L_vec_loop

.L_vec_done:
    # Reduce ymm2 (4 lanes) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2            # xmm2 = [sum0+sum2, sum1+sum3]
    vhaddpd %xmm2, %xmm2, %xmm2            # xmm2 = [sum0+sum1+sum2+sum3, ...]

    # Scalar tail loop: j from n_vec to n-1
.L_scalar_loop:
    cmp     %rdi, %r11
    jge     .L_scalar_done

    # Load A[i][j]
    vmovsd  (%r9, %r11, 8), %xmm5
    # Multiply by y_1[j] and accumulate into xmm2
    vmulsd  (%rcx, %r11, 8), %xmm5, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

    # Update x2[j] += A[i][j] * y_2[i]
    vmulsd  %xmm4, %xmm5, %xmm5            # xmm4 = y_2[i]
    vaddsd  (%rdx, %r11, 8), %xmm5, %xmm0
    vmovsd  %xmm0, (%rdx, %r11, 8)

    inc     %r11
    jmp     .L_scalar_loop

.L_scalar_done:
    # Add accumulated sum to x1[i]
    vaddsd  (%rsi, %r10, 8), %xmm2, %xmm0
    vmovsd  %xmm0, (%rsi, %r10, 8)

    # Advance row pointer: r9 += 8 * n
    lea     (%r9, %rdi, 8), %r9

    # Next row
    inc     %r10
    jmp     .L_outer_loop

.L_done:
    vzeroupper
    ret

.size mvt, .-mvt
