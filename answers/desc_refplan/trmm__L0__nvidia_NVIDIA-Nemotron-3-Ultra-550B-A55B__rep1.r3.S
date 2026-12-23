.section .text
.globl trmm
.type trmm, @function
.align 16
trmm:
    pushq   %rbx                # callee-saved
    pushq   %r12                # callee-saved

    # Broadcast alpha to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n_vec = n & -4 (largest multiple of 4 <= n)
    movq    %rsi, %r12
    andq    $-4, %r12

    # r9 = i = 0
    xorq    %r9, %r9
    # r8 = pointer to row i of B
    movq    %rcx, %r8

.L_outer_loop:
    cmpq    %rdi, %r9           # i < m ?
    jge     .L_end

    # If i == m-1, there are no k > i, so skip the k-loop and just scale the row.
    movq    %rdi, %r10
    subq    $1, %r10            # r10 = m-1
    cmpq    %r10, %r9
    jge     .L_scale_row

    # ------------------------------------------------------------
    # Set up k-loop for this i.
    # k starts at i+1.
    # rax = address of A[k][i] = A + (k*m + i)*8
    # r10 = pointer to row k of B = B + k*n*8
    # r11 = k
    # ------------------------------------------------------------
    leaq    1(%r9), %r11        # r11 = k = i+1
    # Compute initial rax = A + i*8 + (i+1)*m*8
    leaq    (%rdx,%r9,8), %rax  # rax = A + i*8
    movq    %rdi, %r10
    shlq    $3, %r10            # r10 = m*8
    imulq   %r11, %r10          # r10 = (i+1)*m*8
    addq    %r10, %rax          # rax = A + i*8 + (i+1)*m*8

    # Initial row k pointer: r10 = B + (i+1)*n*8 = r8 + n*8
    leaq    (%r8,%rsi,8), %r10

.L_k_loop:
    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2
    # Keep a copy in xmm3 for scalar tail (low 64 bits of ymm2)
    vmovapd %xmm2, %xmm3        # xmm3 = A[k][i]

    # ------------------------------------------------------------
    # Vectorized part: j = 0 .. n_vec-1 step 4
    # ------------------------------------------------------------
    xorq    %rbx, %rbx          # j = 0
    jmp     .L_vec_loop_cond
.L_vec_loop:
    vmovupd (%r10,%rbx,8), %ymm1        # load B[k][j:j+3]
    vmulpd  %ymm2, %ymm1, %ymm1         # ymm1 *= A[k][i]
    vaddpd  (%r8,%rbx,8), %ymm1, %ymm1  # ymm1 += B[i][j:j+3]
    vmovupd %ymm1, (%r8,%rbx,8)         # store B[i][j:j+3]
    addq    $4, %rbx
.L_vec_loop_cond:
    cmpq    %r12, %rbx
    jl      .L_vec_loop

    # ------------------------------------------------------------
    # Scalar tail: j = n_vec .. n-1
    # ------------------------------------------------------------
    movq    %r12, %rbx
.L_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .L_scalar_done
    movsd   (%r10,%rbx,8), %xmm1        # load B[k][j]
    mulsd   %xmm3, %xmm1                # xmm1 *= A[k][i]
    addsd   (%r8,%rbx,8), %xmm1         # xmm1 += B[i][j]
    movsd   %xmm1, (%r8,%rbx,8)         # store B[i][j]
    incq    %rbx
    jmp     .L_scalar_loop
.L_scalar_done:

    # ------------------------------------------------------------
    # Next k
    # ------------------------------------------------------------
    incq    %r11                    # k++
    leaq    (%r10,%rsi,8), %r10     # row_k_ptr += n*8
    leaq    (%rax,%rdi,8), %rax     # A_ptr += m*8
    cmpq    %rdi, %r11
    jl      .L_k_loop

# ------------------------------------------------------------
# Scale row i by alpha
# ------------------------------------------------------------
.L_scale_row:
    # Vector part
    xorq    %rbx, %rbx
    jmp     .L_scale_vec_cond
.L_scale_vec:
    vmovupd (%r8,%rbx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 *= alpha
    vmovupd %ymm1, (%r8,%rbx,8)
    addq    $4, %rbx
.L_scale_vec_cond:
    cmpq    %r12, %rbx
    jl      .L_scale_vec

    # Scalar tail
    movq    %r12, %rbx
.L_scale_scalar:
    cmpq    %rsi, %rbx
    jge     .L_scale_done
    movsd   (%r8,%rbx,8), %xmm1
    mulsd   %xmm0, %xmm1            # xmm1 *= alpha
    movsd   %xmm1, (%r8,%rbx,8)
    incq    %rbx
    jmp     .L_scale_scalar
.L_scale_done:

# ------------------------------------------------------------
# Next i
# ------------------------------------------------------------
    incq    %r9                     # i++
    leaq    (%r8,%rsi,8), %r8       # row_i_ptr += n*8
    jmp     .L_outer_loop

.L_end:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
