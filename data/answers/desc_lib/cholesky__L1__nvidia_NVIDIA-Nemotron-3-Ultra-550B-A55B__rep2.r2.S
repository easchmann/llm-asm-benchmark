.text
.globl cholesky
.type cholesky, @function
.align 16

cholesky:
    # %rdi = n, %rsi = A
    mov     %rdi, %r10                # %r10 = n
    mov     %rsi, %r11                # %r11 = A (base pointer)
    xor     %rcx, %rcx                # %rcx = j = 0
    vxorpd  %xmm5, %xmm5, %xmm5       # %xmm5 = 0.0
    vzeroupper                        # ensure clean AVX state

.L_outer:
    cmp     %r10, %rcx
    jge     .L_success                # if j >= n, return 0

    # row_j_start = A + j * n * 8
    mov     %rcx, %rax
    imul    %r10, %rax                # %rax = j * n
    shl     $3, %rax                  # %rax *= 8
    add     %r11, %rax                # %rax = &A[j][0]
    mov     %rax, %r8                 # %r8 = row_j_start

    # Compute sum of squares of row_j[0 .. j-1]
    test    %rcx, %rcx
    jz      .L_j_zero_sum_sq          # j == 0 -> sum_sq = 0

    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar accumulator for remainder
    xor     %r9, %r9                  # %r9 = k = 0
    mov     %rcx, %rax
    and     $-4, %rax                 # %rax = j rounded down to multiple of 4
    jz      .L_sum_sq_rem

.L_sum_sq_vec:
    vmovupd (%r8, %r9, 8), %ymm2      # load 4 elements of row j
    vmulpd  %ymm2, %ymm2, %ymm2       # square
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate
    add     $4, %r9
    cmp     %rax, %r9
    jl      .L_sum_sq_vec

.L_sum_sq_rem:
    cmp     %rcx, %r9
    jge     .L_sum_sq_hadd
    vmovsd  (%r8, %r9, 8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    inc     %r9
    jmp     .L_sum_sq_rem

.L_sum_sq_hadd:
    # horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0       # %xmm0 = sum_sq

    # d = A[j][j] - sum_sq
    vmovsd  (%r8, %rcx, 8), %xmm1     # A[j][j]
    vsubsd  %xmm0, %xmm1, %xmm1
    ucomisd %xmm5, %xmm1
    jbe     .L_fail                   # if d <= 0 or NaN, fail

    # A[j][j] = sqrt(d)
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %rcx, 8)
    vmovapd %xmm1, %xmm6              # %xmm6 = sqrt_d (preserve for division)

    # Inner loop: i = j+1 .. n-1
    lea     1(%rcx), %rdx             # %rdx = i
    cmp     %r10, %rdx
    jge     .L_next_j                 # no inner iterations

.L_inner_loop:
    # row_i_start = A + i * n * 8
    mov     %rdx, %rax
    imul    %r10, %rax
    shl     $3, %rax
    add     %r11, %rax
    mov     %rax, %r9                 # %r9 = row_i_start

    # dot = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm3, %xmm3, %xmm3
    xor     %rax, %rax                # %rax = k
    test    %rcx, %rcx
    jz      .L_dot_rem
    mov     %rcx, %rsi
    and     $-4, %rsi                 # %rsi = j rounded down to multiple of 4
    jz      .L_dot_rem

.L_dot_vec:
    vmovupd (%r9, %rax, 8), %ymm2     # row_i[k]
    vmovupd (%r8, %rax, 8), %ymm3     # row_j[k]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    cmp     %rsi, %rax
    jl      .L_dot_vec

.L_dot_rem:
    cmp     %rcx, %rax
    jge     .L_dot_hadd
    vmovsd  (%r9, %rax, 8), %xmm2
    vmovsd  (%r8, %rax, 8), %xmm4
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    inc     %rax
    jmp     .L_dot_rem

.L_dot_hadd:
    # horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0       # %xmm0 = dot

    # A[i][j] = (A[i][j] - dot) / sqrt_d
    vmovsd  (%r9, %rcx, 8), %xmm2     # A[i][j]
    vsubsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9, %rcx, 8)

    inc     %rdx
    cmp     %r10, %rdx
    jl      .L_inner_loop

.L_next_j:
    inc     %rcx
    jmp     .L_outer

.L_j_zero_sum_sq:
    # j == 0: sum_sq = 0
    vmovsd  (%r8), %xmm1              # A[0][0]
    ucomisd %xmm5, %xmm1
    jbe     .L_fail
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)
    vmovapd %xmm1, %xmm6              # sqrt_d

    mov     $1, %rdx                  # i = 1
    cmp     %r10, %rdx
    jge     .L_next_j
    jmp     .L_inner_loop

.L_fail:
    mov     %rcx, %rax
    inc     %rax                      # return j+1
    vzeroupper
    ret

.L_success:
    xor     %rax, %rax                # return 0
    vzeroupper
    ret

.size cholesky, .-cholesky
