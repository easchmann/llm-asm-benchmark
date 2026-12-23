.code64
.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    # %rdi = n, %rsi = A
    movq    $0, %rax                  # return value = 0
    testq   %rdi, %rdi
    jle     .Lreturn                  # n <= 0 (though n>=1 per spec)
    xorq    %r8, %r8                  # j = 0

.Louter:
    cmpq    %r8, %rdi
    jge     .Lreturn                  # j >= n -> done, return 0

    # row_j = A + j * n * 8
    movq    %rsi, %r10
    movq    %r8, %rax
    imulq   %rdi, %rax                # rax = j * n
    salq    $3, %rax                  # *8
    addq    %rax, %r10                # r10 = &A[j][0]

    # Compute sum_{k=0}^{j-1} A[j][k]^2
    testq   %r8, %r8
    jz      .Lsum_sq_zero             # j == 0 -> sum_sq = 0

    # Vectorized sum of squares (AVX2, 4 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator
    xorq    %r9, %r9                  # k = 0
    movq    %r8, %rcx
    subq    $4, %rcx                  # rcx = j-4
    jl      .Lsum_sq_scalar           # j < 4 -> scalar

.Lsum_sq_vec:
    vmovupd (%r10, %r9, 8), %ymm1     # load 4 elements
    vmulpd  %ymm1, %ymm1, %ymm1       # square
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %r9
    cmpq    %r9, %rcx
    jge     .Lsum_sq_vec

    # Horizontal sum of ymm0 -> xmm5
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # single hadd suffices
    vmovapd %xmm0, %xmm5              # xmm5 = vector sum

    # Scalar remainder
    cmpq    %r9, %r8
    jle     .Lsum_sq_done
.Lsum_sq_rem:
    vmovsd  (%r10, %r9, 8), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %r9
    cmpq    %r9, %r8
    jg      .Lsum_sq_rem
    jmp     .Lsum_sq_done

.Lsum_sq_scalar:
    vxorpd  %xmm5, %xmm5, %xmm5       # sum_sq = 0
    xorq    %r9, %r9
.Lsum_sq_scalar_loop:
    vmovsd  (%r10, %r9, 8), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %r9
    cmpq    %r9, %r8
    jl      .Lsum_sq_scalar_loop

.Lsum_sq_zero:
    vxorpd  %xmm5, %xmm5, %xmm5       # sum_sq = 0 for j=0

.Lsum_sq_done:
    # d = A[j][j] - sum_sq
    vmovsd  (%r10, %r8, 8), %xmm0     # A[j][j]
    vsubsd  %xmm5, %xmm0, %xmm0
    # d <= 0 -> return j+1
    vxorpd  %xmm1, %xmm1, %xmm1       # zero
    vucomisd %xmm0, %xmm1             # compare d with 0
    jbe     .Lfail                    # jump if d <= 0 (or unordered)
    # sqrt(d)
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10, %r8, 8)     # store A[j][j] = sqrt(d)
    vmovapd %xmm0, %xmm6              # keep sqrt_d in xmm6 for division

    # Loop i = j+1 .. n-1
    movq    %r8, %r9
    incq    %r9                       # i = j+1
.Linner_i:
    cmpq    %r9, %rdi
    jle     .Lnext_j                  # i >= n -> next j

    # row_i = A + i * n * 8
    movq    %rsi, %r11
    movq    %r9, %rax
    imulq   %rdi, %rax
    salq    $3, %rax
    addq    %rax, %r11                # r11 = &A[i][0]

    # Compute dot product of row_i[0..j-1] and row_j[0..j-1]
    testq   %r8, %r8
    jz      .Ldot_zero                # j == 0 -> dot = 0

    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator
    xorq    %rcx, %rcx                # k = 0
    movq    %r8, %rdx
    subq    $4, %rdx                  # rdx = j-4
    jl      .Ldot_scalar

.Ldot_vec:
    vmovupd (%r11, %rcx, 8), %ymm1    # row_i[k..k+3]
    vmovupd (%r10, %rcx, 8), %ymm2    # row_j[k..k+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rcx, %rdx
    jge     .Ldot_vec

    # Horizontal sum -> xmm5
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # single hadd suffices
    vmovapd %xmm0, %xmm5              # xmm5 = vector dot

    # Scalar remainder
    cmpq    %rcx, %r8
    jle     .Ldot_done
.Ldot_rem:
    vmovsd  (%r11, %rcx, 8), %xmm0
    vmovsd  (%r10, %rcx, 8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %rcx
    cmpq    %rcx, %r8
    jg      .Ldot_rem
    jmp     .Ldot_done

.Ldot_scalar:
    vxorpd  %xmm5, %xmm5, %xmm5
    xorq    %rcx, %rcx
.Ldot_scalar_loop:
    vmovsd  (%r11, %rcx, 8), %xmm0
    vmovsd  (%r10, %rcx, 8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %rcx
    cmpq    %rcx, %r8
    jl      .Ldot_scalar_loop
    jmp     .Ldot_done

.Ldot_zero:
    vxorpd  %xmm5, %xmm5, %xmm5

.Ldot_done:
    # A[i][j] = (A[i][j] - dot) / sqrt_d
    vmovsd  (%r11, %r8, 8), %xmm0     # A[i][j]
    vsubsd  %xmm5, %xmm0, %xmm0
    vdivsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %r8, 8)     # store updated A[i][j]

    incq    %r9
    jmp     .Linner_i

.Lnext_j:
    incq    %r8
    jmp     .Louter

.Lfail:
    movq    %r8, %rax
    incq    %rax                      # return j+1

.Lreturn:
    ret

.size cholesky, .-cholesky
