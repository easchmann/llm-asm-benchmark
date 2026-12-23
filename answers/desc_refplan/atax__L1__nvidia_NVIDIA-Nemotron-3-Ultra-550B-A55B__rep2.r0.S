.section .text
.globl atax
.type atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # r11 = n & -4 (vector loop limit)
    mov     %rsi, %r11
    and     $-4, %r11

    # Clear y to zero
    vxorpd  %ymm0, %ymm0, %ymm0        # ymm0 = 0
    xor     %r10, %r10                 # j = 0
clear_y_vec:
    cmp     %r11, %r10
    jge     clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)      # store 4 doubles
    add     $4, %r10
    jmp     clear_y_vec
clear_y_scalar:
    cmp     %rsi, %r10
    jge     row_loop_start
    vmovq   %xmm0, (%r8, %r10, 8)      # store 1 double
    add     $1, %r10
    jmp     clear_y_scalar

row_loop_start:
    test    %rdi, %rdi
    jz      end_function

    # Dot product for current row: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1        # accumulator = 0
    xor     %r10, %r10                 # j = 0
dot_vec_loop:
    cmp     %r11, %r10
    jge     dot_hsum
    vmovupd (%rdx, %r10, 8), %ymm2     # load A[i][j..j+3]
    vmovupd (%rcx, %r10, 8), %ymm3     # load x[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm2        # A * x
    vaddpd  %ymm2, %ymm1, %ymm1        # accumulate
    add     $4, %r10
    jmp     dot_vec_loop

dot_hsum:
    # Horizontal sum of 4 lanes in ymm1 -> xmm0
    vextractf128 $1, %ymm1, %xmm2      # upper 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1        # add to lower 128 bits
    vhaddpd %xmm1, %xmm1, %xmm1        # xmm1[0] += xmm1[1]
    vmovsd  %xmm1, %xmm0               # scalar sum in xmm0

dot_scalar_loop:
    cmp     %rsi, %r10
    jge     store_tmp
    vmovsd  (%rdx, %r10, 8), %xmm1     # A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm2     # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1        # A * x
    vaddsd  %xmm1, %xmm0, %xmm0        # accumulate
    add     $1, %r10
    jmp     dot_scalar_loop

store_tmp:
    vmovsd  %xmm0, (%r9)               # tmp[i] = sum

    # Update y: y[j] += A[i][j] * tmp[i]
    vbroadcastsd (%r9), %ymm1          # broadcast tmp[i] to 4 lanes
    xor     %r10, %r10                 # j = 0
update_y_vec_loop:
    cmp     %r11, %r10
    jge     update_y_scalar_loop
    vmovupd (%rdx, %r10, 8), %ymm2     # load A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2        # A * tmp[i]
    vmovupd (%r8, %r10, 8), %ymm3      # load y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3        # y +=
    vmovupd %ymm3, (%r8, %r10, 8)      # store y
    add     $4, %r10
    jmp     update_y_vec_loop

update_y_scalar_loop:
    cmp     %rsi, %r10
    jge     next_row
    vmovsd  (%rdx, %r10, 8), %xmm2     # A[i][j]
    vmovsd  (%r8, %r10, 8), %xmm3      # y[j]
    vmulsd  %xmm0, %xmm2, %xmm2        # A * tmp[i]
    vaddsd  %xmm2, %xmm3, %xmm3        # y +=
    vmovsd  %xmm3, (%r8, %r10, 8)      # store y
    add     $1, %r10
    jmp     update_y_scalar_loop

next_row:
    lea     (%rdx, %rsi, 8), %rdx      # advance A to next row (8*n bytes)
    add     $8, %r9                    # advance tmp pointer
    dec     %rdi                       # m--
    jmp     row_loop_start

end_function:
    vzeroupper
    ret

.size atax, .-atax
