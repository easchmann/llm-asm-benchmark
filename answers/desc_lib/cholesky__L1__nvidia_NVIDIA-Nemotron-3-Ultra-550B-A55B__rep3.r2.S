.code64
.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    # rdi = n, rsi = A
    mov     rax, 0                  # return value = 0
    test    rdi, rdi
    jle     .Lreturn                # n <= 0 (though n>=1 per spec)
    xor     r8, r8                  # j = 0

.Louter:
    cmp     r8, rdi
    jge     .Lreturn                # j >= n -> done, return 0

    # row_j = A + j * n * 8
    mov     r10, rsi
    mov     rax, r8
    imul    rax, rdi                # rax = j * n
    shl     rax, 3                  # *8
    add     r10, rax                # r10 = &A[j][0]

    # Compute sum_{k=0}^{j-1} A[j][k]^2
    test    r8, r8
    jz      .Lsum_sq_zero           # j == 0 -> sum_sq = 0

    # Vectorized sum of squares (AVX2, 4 doubles per iteration)
    vxorpd  ymm0, ymm0, ymm0        # accumulator
    xor     r9, r9                  # k = 0
    mov     rcx, r8
    sub     rcx, 3                  # rcx = j-3
    jle     .Lsum_sq_scalar         # j <= 3 -> scalar

.Lsum_sq_vec:
    vmovupd ymm1, [r10 + r9*8]      # load 4 elements
    vmulpd  ymm1, ymm1, ymm1        # square
    vaddpd  ymm0, ymm0, ymm1        # accumulate
    add     r9, 4
    cmp     r9, rcx
    jle     .Lsum_sq_vec

    # Horizontal sum of ymm0 -> xmm5
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0
    vmovsd  xmm5, xmm0              # xmm5 = vector sum

    # Scalar remainder
    cmp     r9, r8
    jge     .Lsum_sq_done
.Lsum_sq_rem:
    vmovsd  xmm0, [r10 + r9*8]
    vmulsd  xmm0, xmm0, xmm0
    vaddsd  xmm5, xmm5, xmm0
    inc     r9
    cmp     r9, r8
    jl      .Lsum_sq_rem
    jmp     .Lsum_sq_done

.Lsum_sq_scalar:
    vxorpd  xmm5, xmm5, xmm5        # sum_sq = 0
    xor     r9, r9
.Lsum_sq_scalar_loop:
    vmovsd  xmm0, [r10 + r9*8]
    vmulsd  xmm0, xmm0, xmm0
    vaddsd  xmm5, xmm5, xmm0
    inc     r9
    cmp     r9, r8
    jl      .Lsum_sq_scalar_loop

.Lsum_sq_zero:
    vxorpd  xmm5, xmm5, xmm5        # sum_sq = 0 for j=0

.Lsum_sq_done:
    # d = A[j][j] - sum_sq
    vmovsd  xmm0, [r10 + r8*8]      # A[j][j]
    vsubsd  xmm0, xmm0, xmm5
    # d <= 0 -> return j+1
    vxorpd  xmm1, xmm1, xmm1
    vucomisd xmm0, xmm1
    jbe     .Lfail
    # sqrt(d)
    vsqrtsd xmm0, xmm0, xmm0
    vmovsd  [r10 + r8*8], xmm0      # store A[j][j] = sqrt(d)
    vmovsd  xmm6, xmm0              # keep sqrt_d in xmm6 for division

    # Loop i = j+1 .. n-1
    mov     r9, r8
    inc     r9                      # i = j+1
.Linner_i:
    cmp     r9, rdi
    jge     .Lnext_j                # i >= n -> next j

    # row_i = A + i * n * 8
    mov     r11, rsi
    mov     rax, r9
    imul    rax, rdi
    shl     rax, 3
    add     r11, rax                # r11 = &A[i][0]

    # Compute dot product of row_i[0..j-1] and row_j[0..j-1]
    test    r8, r8
    jz      .Ldot_zero              # j == 0 -> dot = 0

    vxorpd  ymm0, ymm0, ymm0        # accumulator
    xor     rcx, rcx                # k = 0
    mov     rdx, r8
    sub     rdx, 3                  # rdx = j-3
    jle     .Ldot_scalar

.Ldot_vec:
    vmovupd ymm1, [r11 + rcx*8]     # row_i[k..k+3]
    vmovupd ymm2, [r10 + rcx*8]     # row_j[k..k+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rcx, 4
    cmp     rcx, rdx
    jle     .Ldot_vec

    # Horizontal sum -> xmm5
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0
    vhaddpd xmm0, xmm0, xmm0
    vmovsd  xmm5, xmm0              # xmm5 = vector dot

    # Scalar remainder
    cmp     rcx, r8
    jge     .Ldot_done
.Ldot_rem:
    vmovsd  xmm0, [r11 + rcx*8]
    vmovsd  xmm1, [r10 + rcx*8]
    vmulsd  xmm0, xmm0, xmm1
    vaddsd  xmm5, xmm5, xmm0
    inc     rcx
    cmp     rcx, r8
    jl      .Ldot_rem
    jmp     .Ldot_done

.Ldot_scalar:
    vxorpd  xmm5, xmm5, xmm5
    xor     rcx, rcx
.Ldot_scalar_loop:
    vmovsd  xmm0, [r11 + rcx*8]
    vmovsd  xmm1, [r10 + rcx*8]
    vmulsd  xmm0, xmm0, xmm1
    vaddsd  xmm5, xmm5, xmm0
    inc     rcx
    cmp     rcx, r8
    jl      .Ldot_scalar_loop
    jmp     .Ldot_done

.Ldot_zero:
    vxorpd  xmm5, xmm5, xmm5

.Ldot_done:
    # A[i][j] = (A[i][j] - dot) / sqrt_d
    vmovsd  xmm0, [r11 + r8*8]      # A[i][j]
    vsubsd  xmm0, xmm0, xmm5
    vdivsd  xmm0, xmm0, xmm6
    vmovsd  [r11 + r8*8], xmm0      # store updated A[i][j]

    inc     r9
    jmp     .Linner_i

.Lnext_j:
    inc     r8
    jmp     .Louter

.Lfail:
    mov     rax, r8
    inc     rax                     # return j+1

.Lreturn:
    ret

.size cholesky, .-cholesky
