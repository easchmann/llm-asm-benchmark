.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    # r12 = n_vec = n & -4 (vector loop limit)
    mov %rsi, %r12
    and $~3, %r12

    # r13 = stride_B = 8 * n (bytes between rows of B)
    mov %rsi, %r13
    shl $3, %r13

    # r14 = stride_A = 8 * m (bytes between rows of A)
    mov %rdi, %r14
    shl $3, %r14

    # Broadcast alpha to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Outer loop index i (row of B being updated)
    xor %r9, %r9            # i = 0
    mov %rcx, %r8           # row_i_ptr = B
    xor %r15, %r15          # i_stride_A = i * stride_A (initially 0)

.Louter_loop:
    cmp %rdi, %r9           # if i >= m, exit
    jge .Lend_outer

    # Initialize inner loop over k (rows below i)
    mov %r9, %r11
    inc %r11                # k = i + 1

    # row_k_ptr = row_i_ptr + stride_B
    mov %r8, %r10
    add %r13, %r10

    # A_k_i_ptr = A + i*8 + i_stride_A + stride_A
    lea (%rdx,%r9,8), %rax  # A + i*8
    add %r15, %rax          # + i*stride_A
    add %r14, %rax          # + stride_A (for k = i+1)

.Linner_k:
    cmp %rdi, %r11          # if k >= m, end inner loop
    jge .Lend_inner_k

    # Load A[k][i] and broadcast to ymm2
    vmovsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vectorized update of row i: B[i][j] += A[k][i] * B[k][j] for j in [0, n_vec)
    xor %rbx, %rbx          # j = 0
    test %r12, %r12
    jz .Lscalar_tail

.Lvector_loop:
    vmovupd (%r8,%rbx,8), %ymm3        # load B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4       # load B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4         # ymm4 *= A[k][i]
    vaddpd %ymm4, %ymm3, %ymm3         # ymm3 += ymm4
    vmovupd %ymm3, (%r8,%rbx,8)        # store B[i][j..j+3]
    add $4, %rbx
    cmp %r12, %rbx
    jl .Lvector_loop

# Scalar tail for remaining columns (j from n_vec to n-1)
.Lscalar_tail:
    cmp %rsi, %rbx
    jge .Lend_scalar_tail
.Lscalar_loop:
    vmovsd (%r8,%rbx,8), %xmm3         # load B[i][j]
    vmovsd (%r10,%rbx,8), %xmm4        # load B[k][j]
    vmulsd %xmm2, %xmm4, %xmm4         # xmm4 *= A[k][i]
    vaddsd %xmm4, %xmm3, %xmm3         # xmm3 += xmm4
    vmovsd %xmm3, (%r8,%rbx,8)         # store B[i][j]
    inc %rbx
    cmp %rsi, %rbx
    jl .Lscalar_loop
.Lend_scalar_tail:

    # Advance to next k
    inc %r11
    add %r14, %rax          # A_k_i_ptr += stride_A
    add %r13, %r10          # row_k_ptr += stride_B
    jmp .Linner_k

.Lend_inner_k:
    # Scale row i by alpha: B[i] *= alpha
    xor %rbx, %rbx
    test %r12, %r12
    jz .Lscalar_scale

.Lvector_scale:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add $4, %rbx
    cmp %r12, %rbx
    jl .Lvector_scale

.Lscalar_scale:
    cmp %rsi, %rbx
    jge .Lend_scale
.Lscalar_scale_loop:
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    inc %rbx
    cmp %rsi, %rbx
    jl .Lscalar_scale_loop
.Lend_scale:

    # Advance to next row i
    inc %r9
    add %r13, %r8           # row_i_ptr += stride_B
    add %r14, %r15          # i_stride_A += stride_A
    jmp .Louter_loop

.Lend_outer:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
