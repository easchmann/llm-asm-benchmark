.section .text
.globl atax
.type atax, @function
atax:
    # rdi = m (rows)
    # rsi = n (cols)
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp
    # r10 = column index j
    # r11 = n rounded down to multiple of 4
    # ymm0 = zero vector
    # ymm1 = dot product accumulator (vector)
    # ymm2, ymm3 = temporaries
    # ymm4 = broadcast s
    # xmm1 = scalar dot product sum (after reduction)

    # Compute r11 = n & -4
    mov    %rsi, %r11
    and    $-4, %r11

    # Clear y to zero
    vxorpd %ymm0, %ymm0, %ymm0        # ymm0 = 0 (also zeros xmm0)
    xor    %r10, %r10                 # j = 0
.L_clear_y_vec:
    cmp    %r10, %r11
    jge    .L_clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)     # store 4 zeros
    add    $4, %r10
    jmp    .L_clear_y_vec
.L_clear_y_scalar:
    cmp    %r10, %rsi
    jge    .L_clear_y_done
    vmovsd %xmm0, (%r8, %r10, 8)      # store one zero (xmm0 already zero)
    inc    %r10
    jmp    .L_clear_y_scalar
.L_clear_y_done:

    # Outer loop over rows (m iterations)
    test   %rdi, %rdi
    jle    .L_done                    # m >= 1 per spec, but guard anyway
.L_row_loop:
    # Dot product: s = A[i] * x
    vxorpd %ymm1, %ymm1, %ymm1        # clear vector accumulator
    xor    %r10, %r10                 # j = 0
.L_dot_vec:
    cmp    %r10, %r11
    jge    .L_dot_scalar
    vmovupd (%rdx, %r10, 8), %ymm2    # load 4 elements of A row
    vmovupd (%rcx, %r10, 8), %ymm3    # load 4 elements of x
    vmulpd %ymm3, %ymm2, %ymm2        # ymm2 = A * x
    vaddpd %ymm2, %ymm1, %ymm1        # accumulate
    add    $4, %r10
    jmp    .L_dot_vec
.L_dot_scalar:
    # Reduce ymm1 to scalar in xmm1
    vextractf128 $1, %ymm1, %xmm2     # high 128 bits
    vaddpd %xmm2, %xmm1, %xmm1        # add high two to low two
    vpermilpd $1, %xmm1, %xmm2        # swap the two doubles
    vaddsd %xmm2, %xmm1, %xmm1        # xmm1[0] = total sum
    # Scalar remainder loop
.L_dot_scalar_loop:
    cmp    %r10, %rsi
    jge    .L_dot_done
    vmovsd (%rdx, %r10, 8), %xmm2     # load A[i][j]
    vmovsd (%rcx, %r10, 8), %xmm3     # load x[j]
    vmulsd %xmm3, %xmm2, %xmm2        # multiply
    vaddsd %xmm2, %xmm1, %xmm1        # accumulate
    inc    %r10
    jmp    .L_dot_scalar_loop
.L_dot_done:
    # Store dot product to tmp[i]
    vmovsd %xmm1, (%r9)

    # Broadcast s to ymm4 for y update
    vbroadcastsd (%r9), %ymm4

    # Update y: y += A[i] * s
    xor    %r10, %r10                 # j = 0
.L_update_vec:
    cmp    %r10, %r11
    jge    .L_update_scalar
    vmovupd (%rdx, %r10, 8), %ymm2    # load 4 elements of A row
    vmulpd %ymm4, %ymm2, %ymm2        # multiply by s
    vmovupd (%r8, %r10, 8), %ymm3     # load y
    vaddpd %ymm2, %ymm3, %ymm3        # y += A*s
    vmovupd %ymm3, (%r8, %r10, 8)     # store y
    add    $4, %r10
    jmp    .L_update_vec
.L_update_scalar:
    cmp    %r10, %rsi
    jge    .L_update_done
    vmovsd (%rdx, %r10, 8), %xmm2     # load A[i][j]
    vmovsd (%r8, %r10, 8), %xmm3      # load y[j]
    vmulsd %xmm1, %xmm2, %xmm2        # xmm2 = A * s (xmm1 holds s)
    vaddsd %xmm2, %xmm3, %xmm3        # y += A*s
    vmovsd %xmm3, (%r8, %r10, 8)      # store y
    inc    %r10
    jmp    .L_update_scalar
.L_update_done:

    # Advance to next row
    lea    (%rdx, %rsi, 8), %rdx      # rdx += 8 * n
    add    $8, %r9                    # tmp += 8
    dec    %rdi
    jnz    .L_row_loop

.L_done:
    vzeroupper
    ret
.size atax, .-atax
