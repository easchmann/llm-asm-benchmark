    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D

    movq    %rdi, %r10          # r10 = ni
    movq    %rsi, %r11          # r11 = nj
    movq    %rdx, %r12          # r12 = nk
    movq    %rcx, %r13          # r13 = nl

    movq    16(%rbp), %r14      # r14 = B
    movq    24(%rbp), %r15      # r15 = C
    movq    32(%rbp), %rbx      # rbx = D

    # Step 1: tmp = alpha * A * B   (tmp is ni x nj)
    # Loop over i (0..ni-1), j (0..nj-1), k (0..nk-1)
    # For each tmp[i*nj + j] = sum_k alpha * A[i*nk + k] * B[k*nj + j]

    vbroadcastsd %xmm0, %ymm0   # alpha in all lanes (for AVX)

    xorq    %rax, %rax          # i = 0
.Li_loop1:
    cmp     %r10, %rax
    jge     .Ldone_tmp

    xorq    %rcx, %rcx          # j = 0
.Lj_loop1:
    cmp     %r11, %rcx
    jge     .Lnext_i1

    # zero the accumulator for this (i,j)
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rdx, %rdx          # k = 0

.Lk_loop1:
    cmp     %r12, %rdx
    jge     .Lstore_tmp

    # load A[i*nk + k] and B[k*nj + j]
    movq    %rax, %rsi
    imulq   %r12, %rsi
    addq    %rdx, %rsi          # rsi = i*nk + k
    vmovsd  (%r9,%rsi,8), %xmm4   # xmm4 = A[i][k]

    movq    %rdx, %rdi
    imulq   %r11, %rdi
    addq    %rcx, %rdi          # rdi = k*nj + j
    vmovsd  (%r14,%rdi,8), %xmm5   # xmm5 = B[k][j]

    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2   # accumulate

    incq    %rdx
    jmp     .Lk_loop1

.Lstore_tmp:
    # multiply accumulated sum by alpha
    vmulsd  %xmm0, %xmm2, %xmm2
    # store to tmp[i*nj + j]
    movq    %rax, %rsi
    imulq   %r11, %rsi
    addq    %rcx, %rsi
    vmovsd  %xmm2, (%r8,%rsi,8)

    incq    %rcx
    jmp     .Lj_loop1

.Lnext_i1:
    incq    %rax
    jmp     .Li_loop1

.Ldone_tmp:

    # Step 2: D = alpha * A * B * C + beta * D
    #   = (tmp) * C + beta * D    where tmp = alpha A B

    # Loop over i (0..ni-1), l (0..nl-1)
    xorq    %rax, %rax          # i = 0
.Li_loop2:
    cmp     %r10, %rax
    jge     .Ldone

    xorq    %rcx, %rcx          # l = 0
.Ll_loop2:
    cmp     %r13, %rcx
    jge     .Lnext_i2

    # D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rcx, %rsi          # index for D[i][l]
    vmovsd  (%rbx,%rsi,8), %xmm6  # xmm6 = beta * D[i][l] initially

    vmulsd  %xmm1, %xmm6, %xmm6   # xmm6 = beta * D[i][l]

    xorq    %rdx, %rdx          # j = 0
    vxorpd  %xmm7, %xmm7, %xmm7   # accumulator for sum_j

.Lj_loop2:
    cmp     %r11, %rdx
    jge     .Lstore_D

    # load tmp[i*nj + j]
    movq    %rax, %rsi
    imulq   %r11, %rsi
    addq    %rdx, %rsi
    vmovsd  (%r8,%rsi,8), %xmm8   # xmm8 = tmp[i][j]

    # load C[j*nl + l]
    movq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    vmovsd  (%r15,%rdi,8), %xmm9   # xmm9 = C[j][l]

    vmulsd  %xmm8, %xmm9, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7

    incq    %rdx
    jmp     .Lj_loop2

.Lstore_D:
    vaddsd  %xmm7, %xmm6, %xmm6   # beta*D[i][l] + sum
    vmovsd  %xmm6, (%rbx,%rsi,8)  # store back to D[i][l]

    incq    %rcx
    jmp     .Ll_loop2

.Lnext_i2:
    incq    %rax
    jmp     .Li_loop2

.Ldone:
    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
