.section .text
.globl atax
.type atax, @function
atax:
    # Arguments: m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9
    # r11 = n rounded down to multiple of 4
    movq    %rsi, %r11
    andq    $-4, %r11

    # ------------------------------------------------------------------
    # Clear y to zero
    # ------------------------------------------------------------------
    xorq    %r10, %r10                # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0       # zero vector

.clear_y_vec:
    cmpq    %r11, %r10
    jge     .clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)     # store 4 zeros
    addq    $4, %r10
    jmp     .clear_y_vec

.clear_y_scalar:
    cmpq    %rsi, %r10
    jge     .row_loop
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8, %r10, 8)     # store 1 zero
    addq    $1, %r10
    jmp     .clear_y_scalar

# ----------------------------------------------------------------------
# Main loop over rows i = 0 .. m-1
# rdi = remaining rows, rdx = current row of A, r9 = current tmp[i]
# ----------------------------------------------------------------------
.row_loop:
    # ----- Dot product: tmp[i] = sum_j A[i][j] * x[j] -----
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    xorq    %r10, %r10                # j = 0

.dot_vec:
    cmpq    %r11, %r10
    jge     .dot_hsum                 # exit vector part when j >= n4
    vmovupd (%rdx, %r10, 8), %ymm1    # load A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm2    # load x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1       # ymm1 = A * x
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %r10
    jmp     .dot_vec

.dot_hsum:
    # Horizontal sum of ymm0 (4 lanes) -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1     # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add upper to lower
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add the two lanes

.dot_scalar:
    cmpq    %rsi, %r10
    jge     .dot_store
    vmovsd  (%rdx, %r10, 8), %xmm1    # load A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm2    # load x[j]
    vmulsd  %xmm2, %xmm1, %xmm1       # multiply
    vaddsd  %xmm1, %xmm0, %xmm0       # add to scalar sum
    addq    $1, %r10
    jmp     .dot_scalar

.dot_store:
    vmovsd  %xmm0, (%r9)              # store tmp[i]

    # ----- Update y: y[j] += A[i][j] * tmp[i] -----
    vbroadcastsd (%r9), %ymm0         # broadcast tmp[i] to 4 lanes
    xorq    %r10, %r10                # j = 0

.update_y_vec:
    cmpq    %r11, %r10
    jge     .update_y_scalar
    vmovupd (%rdx, %r10, 8), %ymm1    # load A[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # ymm1 = A * tmp[i]
    vmovupd (%r8, %r10, 8), %ymm2     # load y[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1       # ymm1 += y
    vmovupd %ymm1, (%r8, %r10, 8)     # store y[j..j+3]
    addq    $4, %r10
    jmp     .update_y_vec

.update_y_scalar:
    cmpq    %rsi, %r10
    jge     .next_row
    vmovsd  (%rdx, %r10, 8), %xmm1    # load A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1       # multiply by tmp[i] (in xmm0)
    vmovsd  (%r8, %r10, 8), %xmm2     # load y[j]
    vaddsd  %xmm2, %xmm1, %xmm1       # add
    vmovsd  %xmm1, (%r8, %r10, 8)     # store y[j]
    addq    $1, %r10
    jmp     .update_y_scalar

.next_row:
    # Advance pointers for next row
    leaq    (%rdx, %rsi, 8), %rdx     # rdx += n * 8 (next row)
    addq    $8, %r9                   # tmp pointer += 8
    decq    %rdi                      # m--
    jg      .row_loop                 # loop while m > 0

    vzeroupper
    ret

.size atax, .-atax
