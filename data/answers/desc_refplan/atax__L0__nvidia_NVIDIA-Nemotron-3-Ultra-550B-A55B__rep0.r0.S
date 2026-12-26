.section .text
.globl atax
.type atax, @function
atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    # r11 = n rounded down to a multiple of 4 (end of vector loops)
    mov     %rsi, %r11
    and     $-4, %r11

    # ------------------------------------------------------------
    # Clear y[0..n-1] = 0.0
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0          # zero vector
    xor     %r10, %r10                   # j = 0

.L_clear_y_vec:
    cmp     %r11, %r10
    jge     .L_clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)        # store 4 zeros
    add     $4, %r10
    jmp     .L_clear_y_vec

.L_clear_y_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0          # zero scalar
    cmp     %rsi, %r10
    jge     .L_row_loop
    vmovsd  %xmm0, (%r8, %r10, 8)        # store 1 zero
    inc     %r10
    jmp     .L_clear_y_scalar

# ------------------------------------------------------------
# Outer loop over rows i = 0 .. m-1
# rdi = remaining rows, rdx = current row of A, r9 = current tmp slot
# ------------------------------------------------------------
.L_row_loop:
    test    %rdi, %rdi
    jz      .L_done

    # --------------------------------------------------------
    # Dot product: tmp[i] = sum_j A[i][j] * x[j]
    # --------------------------------------------------------
    vxorpd  %ymm1, %ymm1, %ymm1          # vector accumulator
    xor     %r10, %r10                   # j = 0

    # Vector part (4 doubles per iteration)
.L_dot_vec:
    cmp     %r11, %r10
    jge     .L_dot_hsum
    vmovupd (%rdx, %r10, 8), %ymm2       # load A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm3       # load x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2          # A * x
    vaddpd  %ymm2, %ymm1, %ymm1          # accumulate
    add     $4, %r10
    jmp     .L_dot_vec

    # Horizontal sum of ymm1 -> xmm1 (low 64 bits hold the sum)
.L_dot_hsum:
    vextractf128 $1, %ymm1, %xmm2        # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1          # add high to low
    vhaddpd %xmm1, %xmm1, %xmm1          # pairwise add -> [sum, sum]

    # Scalar remainder
    cmp     %rsi, %r10
    jge     .L_store_tmp
.L_dot_scalar:
    vmovsd  (%rdx, %r10, 8), %xmm2       # A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm3       # x[j]
    vmulsd  %xmm3, %xmm2, %xmm2          # A * x
    vaddsd  %xmm2, %xmm1, %xmm1          # accumulate
    inc     %r10
    cmp     %rsi, %r10
    jl      .L_dot_scalar

.L_store_tmp:
    vmovsd  %xmm1, (%r9)                 # tmp[i] = sum

    # Broadcast sum to all lanes of ymm1 for the y update
    vbroadcastsd (%r9), %ymm1            # ymm1 = [sum, sum, sum, sum]

    # --------------------------------------------------------
    # Update y: y[j] += A[i][j] * tmp[i]
    # --------------------------------------------------------
    xor     %r10, %r10                   # j = 0

    # Vector part
.L_update_y_vec:
    cmp     %r11, %r10
    jge     .L_update_y_scalar
    vmovupd (%rdx, %r10, 8), %ymm2       # load A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2          # A * sum
    vmovupd (%r8, %r10, 8), %ymm3        # load y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3          # y +=
    vmovupd %ymm3, (%r8, %r10, 8)        # store y
    add     $4, %r10
    jmp     .L_update_y_vec

    # Scalar remainder (xmm1 holds sum in its low 64 bits)
.L_update_y_scalar:
    cmp     %rsi, %r10
    jge     .L_next_row
.L_update_y_scalar_loop:
    vmovsd  (%rdx, %r10, 8), %xmm2       # A[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2          # A * sum
    vmovsd  (%r8, %r10, 8), %xmm3        # y[j]
    vaddsd  %xmm2, %xmm3, %xmm3          # y +=
    vmovsd  %xmm3, (%r8, %r10, 8)        # store y
    inc     %r10
    cmp     %rsi, %r10
    jl      .L_update_y_scalar_loop

# ------------------------------------------------------------
# Advance to next row
# ------------------------------------------------------------
.L_next_row:
    lea     (%rdx, %rsi, 8), %rdx        # rdx += 8*n (next row of A)
    add     $8, %r9                      # r9  += 8   (next tmp slot)
    dec     %rdi
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret

.size atax, .-atax
