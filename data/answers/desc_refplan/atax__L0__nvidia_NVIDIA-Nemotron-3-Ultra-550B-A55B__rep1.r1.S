.section .text
.globl atax
.type atax, @function
atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp

    # Compute n4 = n & -4 (largest multiple of 4 <= n)
    mov     %rsi, %r11
    andq    $-4, %r11

    # Clear y array
    vxorpd  %ymm0, %ymm0, %ymm0          # zero vector
    xor     %r10, %r10                   # j = 0

.clear_y_vec:
    cmp     %r10, %r11
    jge     .clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)        # store 4 zeros
    add     $4, %r10
    jmp     .clear_y_vec

.clear_y_scalar:
    cmp     %r10, %rsi
    jge     .clear_y_done
    vmovsd  %xmm0, (%r8, %r10, 8)        # store 1 zero
    add     $1, %r10
    jmp     .clear_y_scalar

.clear_y_done:

    # Main loop over rows (m iterations)
    test    %rdi, %rdi
    jz      .done

.row_loop:
    # Dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0          # accumulator = 0
    xor     %r10, %r10                   # j = 0

.dot_vec:
    cmp     %r10, %r11
    jge     .dot_vec_done
    vmovupd (%rdx, %r10, 8), %ymm1       # load 4 A elements
    vmulpd  (%rcx, %r10, 8), %ymm1, %ymm1 # multiply by 4 x elements
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    add     $4, %r10
    jmp     .dot_vec

.dot_vec_done:
    # Horizontal sum of ymm0 -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1        # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0          # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0          # sum the two doubles

.dot_scalar:
    cmp     %r10, %rsi
    jge     .dot_scalar_done
    vmovsd  (%rdx, %r10, 8), %xmm1       # load A[i][j]
    vmulsd  (%rcx, %r10, 8), %xmm1, %xmm1 # multiply by x[j]
    vaddsd  %xmm1, %xmm0, %xmm0          # accumulate into scalar xmm0
    add     $1, %r10
    jmp     .dot_scalar

.dot_scalar_done:
    vmovsd  %xmm0, (%r9)                 # store tmp[i]

    # Broadcast tmp[i] to all lanes of ymm2
    vbroadcastsd (%r9), %ymm2

    # Update y: y[j] += A[i][j] * tmp[i]
    xor     %r10, %r10                   # j = 0

.y_vec:
    cmp     %r10, %r11
    jge     .y_scalar
    vmovupd (%rdx, %r10, 8), %ymm1       # load 4 A elements
    vmulpd  %ymm2, %ymm1, %ymm1          # multiply by tmp[i]
    vmovupd (%r8, %r10, 8), %ymm3        # load 4 y elements
    vaddpd  %ymm1, %ymm3, %ymm3          # add
    vmovupd %ymm3, (%r8, %r10, 8)        # store 4 y elements
    add     $4, %r10
    jmp     .y_vec

.y_scalar:
    cmp     %r10, %rsi
    jge     .y_scalar_done
    vmovsd  (%rdx, %r10, 8), %xmm1       # load A[i][j]
    vmulsd  (%r9), %xmm1, %xmm1          # multiply by tmp[i]
    vaddsd  (%r8, %r10, 8), %xmm1, %xmm1 # add y[j]
    vmovsd  %xmm1, (%r8, %r10, 8)        # store y[j]
    add     $1, %r10
    jmp     .y_scalar

.y_scalar_done:
    # Advance to next row
    lea     (%rdx, %rsi, 8), %rdx        # A += n * 8
    add     $8, %r9                      # tmp += 8
    dec     %rdi
    jnz     .row_loop

.done:
    vzeroupper
    ret

.size atax, .-atax
