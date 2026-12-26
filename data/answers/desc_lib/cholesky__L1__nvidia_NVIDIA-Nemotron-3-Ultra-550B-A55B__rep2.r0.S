.text
.globl cholesky
.type cholesky, @function
.align 16

cholesky:
    # rdi = n, rsi = A
    mov     r10, rdi                # r10 = n (caller-saved, keep for whole function)
    mov     r11, rsi                # r11 = A (base pointer)
    xor     rcx, rcx                # rcx = j = 0
    vxorpd  xmm5, xmm5, xmm5        # xmm5 = 0.0 (constant zero)
    vzeroupper                      # ensure clean AVX state

.L_outer:
    cmp     rcx, r10
    jge     .L_success              # if j >= n, return 0

    # row_j_start = A + j * n * 8
    mov     rax, rcx
    imul    rax, r10                # rax = j * n
    shl     rax, 3                  # rax *= 8
    add     rax, r11                # rax = &A[j][0]
    mov     r8, rax                 # r8 = row_j_start

    # Compute sum of squares of row_j[0 .. j-1]
    test    rcx, rcx
    jz      .L_j_zero_sum_sq        # j == 0 -> sum_sq = 0

    vxorpd  ymm0, ymm0, ymm0        # vector accumulator
    vxorpd  xmm3, xmm3, xmm3        # scalar accumulator for remainder
    xor     r9, r9                  # r9 = k = 0
    mov     rax, rcx
    and     rax, -4                 # rax = j rounded down to multiple of 4
    jz      .L_sum_sq_rem

.L_sum_sq_vec:
    vmovupd ymm2, [r8 + r9*8]       # load 4 elements of row j
    vmulpd  ymm2, ymm2, ymm2        # square
    vaddpd  ymm0, ymm0, ymm2        # accumulate
    add     r9, 4
    cmp     r9, rax
    jl      .L_sum_sq_vec

.L_sum_sq_rem:
    cmp     r9, rcx
    jge     .L_sum_sq_hadd
    vmovsd  xmm2, [r8 + r9*8]
    vmulsd  xmm2, xmm2, xmm2
    vaddsd  xmm3, xmm3, xmm2
    inc     r9
    jmp     .L_sum_sq_rem

.L_sum_sq_hadd:
    # horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    vextractf128 xmm4, ymm0, 1
    vaddpd  xmm0, xmm0, xmm4
    vhaddpd xmm0, xmm0, xmm0
    vaddsd  xmm0, xmm0, xmm3        # xmm0 = sum_sq

    # d = A[j][j] - sum_sq
    vmovsd  xmm1, [r8 + rcx*8]      # A[j][j]
    vsubsd  xmm1, xmm1, xmm0
    ucomisd xmm1, xmm5
    jbe     .L_fail                 # if d <= 0 or NaN, fail

    # A[j][j] = sqrt(d)
    vsqrtsd xmm1, xmm1, xmm1
    vmovsd  [r8 + rcx*8], xmm1
    vmovapd xmm6, xmm1              # xmm6 = sqrt_d (preserve for division)

    # Inner loop: i = j+1 .. n-1
    lea     rdx, [rcx + 1]          # rdx = i
    cmp     rdx, r10
    jge     .L_next_j               # no inner iterations

.L_inner_loop:
    # row_i_start = A + i * n * 8
    mov     rax, rdx
    imul    rax, r10
    shl     rax, 3
    add     rax, r11
    mov     r9, rax                 # r9 = row_i_start

    # dot = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  xmm3, xmm3, xmm3
    xor     rax, rax                # rax = k
    test    rcx, rcx
    jz      .L_dot_rem
    mov     rsi, rcx
    and     rsi, -4                 # rsi = j rounded down to multiple of 4
    jz      .L_dot_rem

.L_dot_vec:
    vmovupd ymm2, [r9 + rax*8]      # row_i[k]
    vmovupd ymm3, [r8 + rax*8]      # row_j[k]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm0, ymm0, ymm2
    add     rax, 4
    cmp     rax, rsi
    jl      .L_dot_vec

.L_dot_rem:
    cmp     rax, rcx
    jge     .L_dot_hadd
    vmovsd  xmm2, [r9 + rax*8]
    vmovsd  xmm4, [r8 + rax*8]
    vmulsd  xmm2, xmm2, xmm4
    vaddsd  xmm3, xmm3, xmm2
    inc     rax
    jmp     .L_dot_rem

.L_dot_hadd:
    vextractf128 xmm4, ymm0, 1
    vaddpd  xmm0, xmm0, xmm4
    vhaddpd xmm0, xmm0, xmm0
    vaddsd  xmm0, xmm0, xmm3        # xmm0 = dot

    # A[i][j] = (A[i][j] - dot) / sqrt_d
    vmovsd  xmm2, [r9 + rcx*8]      # A[i][j]
    vsubsd  xmm2, xmm2, xmm0
    vdivsd  xmm2, xmm2, xmm6
    vmovsd  [r9 + rcx*8], xmm2

    inc     rdx
    cmp     rdx, r10
    jl      .L_inner_loop

.L_next_j:
    inc     rcx
    jmp     .L_outer

.L_j_zero_sum_sq:
    # j == 0: sum_sq = 0
    vmovsd  xmm1, [r8]              # A[0][0]
    ucomisd xmm1, xmm5
    jbe     .L_fail
    vsqrtsd xmm1, xmm1, xmm1
    vmovsd  [r8], xmm1
    vmovapd xmm6, xmm1              # sqrt_d

    mov     rdx, 1                  # i = 1
    cmp     rdx, r10
    jge     .L_next_j
    jmp     .L_inner_loop

.L_fail:
    mov     rax, rcx
    inc     rax                     # return j+1
    vzeroupper
    ret

.L_success:
    xor     rax, rax                # return 0
    vzeroupper
    ret

.size cholesky, .-cholesky
