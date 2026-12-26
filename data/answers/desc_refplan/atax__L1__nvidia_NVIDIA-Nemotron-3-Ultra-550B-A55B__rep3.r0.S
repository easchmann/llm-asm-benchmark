.section .text
.globl atax
.type atax, @function
.align 16
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # Compute n & -4 into r11 (end of vector part)
    mov     %rsi, %r11
    andq    $-4, %r11

    # Compute row stride = 8 * n into rax
    mov     %rsi, %rax
    shl     $3, %rax          # rax = 8 * n

    # Clear y to zero
    vxorpd  %ymm0, %ymm0, %ymm0        # ymm0 = 0
    xor     %r10, %r10                 # j = 0
clear_y_vec:
    cmp     %r11, %r10
    jge     clear_y_scalar
    vmovupd %ymm0, (%r8, %r10, 8)      # store 4 zeros
    add     $4, %r10
    jmp     clear_y_vec
clear_y_scalar:
    cmp     %rsi, %r10
    jge     clear_y_done
    vmovsd  %xmm0, (%r8, %r10, 8)      # store 1 zero
    add     $1, %r10
    jmp     clear_y_scalar
clear_y_done:

    # Main loop over rows (m iterations)
row_loop:
    # Dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0
    xor     %r10, %r10                 # j = 0
dot_vec:
    cmp     %r11, %r10
    jge     dot_hsum
    vmovupd (%rdx, %r10, 8), %ymm2     # load 4 doubles from A
    vmovupd (%rcx, %r10, 8), %ymm3     # load 4 doubles from x
    vmulpd  %ymm3, %ymm2, %ymm2        # ymm2 = A * x
    vaddpd  %ymm2, %ymm0, %ymm0        # accumulate
    add     $4, %r10
    jmp     dot_vec
dot_hsum:
    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1      # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # add upper to lower
    vhaddpd %xmm0, %xmm0, %xmm0        # sum the two lanes -> low 64 bits hold total
dot_scalar:
    cmp     %rsi, %r10
    jge     dot_done
    vmovsd  (%rdx, %r10, 8), %xmm2     # load A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm3     # load x[j]
    vmulsd  %xmm3, %xmm2, %xmm2        # multiply
    vaddsd  %xmm2, %xmm0, %xmm0        # accumulate into scalar sum
    add     $1, %r10
    jmp     dot_scalar
dot_done:
    vmovsd  %xmm0, (%r9)               # store tmp[i]

    # Update y: y[j] += A[i][j] * tmp[i]
    vbroadcastsd (%r9), %ymm1          # broadcast tmp[i] to all lanes
    xor     %r10, %r10                 # j = 0
update_y_vec:
    cmp     %r11, %r10
    jge     update_y_scalar
    vmovupd (%rdx, %r10, 8), %ymm2     # load A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2        # multiply by tmp[i]
    vmovupd (%r8, %r10, 8), %ymm3      # load y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3        # add
    vmovupd %ymm3, (%r8, %r10, 8)      # store y
    add     $4, %r10
    jmp     update_y_vec
update_y_scalar:
    cmp     %rsi, %r10
    jge     update_y_done
    vmovsd  (%rdx, %r10, 8), %xmm2     # load A[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2        # multiply by tmp[i]
    vaddsd  (%r8, %r10, 8), %xmm2, %xmm2 # load y[j], add
    vmovsd  %xmm2, (%r8, %r10, 8)      # store y[j]
    add     $1, %r10
    jmp     update_y_scalar
update_y_done:

    # Advance to next row
    add     %rax, %rdx                 # rdx += 8*n
    add     $8, %r9                    # r9 += 8 (next tmp element)
    dec     %rdi                       # m--
    jnz     row_loop

    vzeroupper
    ret

.size atax, .-atax
