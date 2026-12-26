.text
.global trmm
.type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12

    vbroadcastsd  %xmm0, %ymm0          # ymm0 = [alpha, alpha, alpha, alpha]

    movq    %rsi, %r12
    andq    $-4, %r12                   # r12 = n & -4 (vector loop bound)

    xorq    %r9, %r9                    # i = 0
.L_i_loop:
    # r8 = B + 8 * n * i
    movq    %r9, %rax
    imulq   %rsi, %rax                  # rax = i * n
    shlq    $3, %rax                    # rax = 8 * i * n
    addq    %rcx, %rax                  # rax = B + 8 * i * n
    movq    %rax, %r8                   # r8 = &B[i][0]

    # k loop: k = i+1 .. m-1
    movq    %r9, %r11
    incq    %r11                        # k = i+1
    cmpq    %rdi, %r11
    jge     .L_k_loop_end

.L_k_loop:
    # r10 = B + 8 * n * k
    movq    %r11, %rax
    imulq   %rsi, %rax                  # rax = k * n
    shlq    $3, %rax                    # rax = 8 * k * n
    addq    %rcx, %rax                  # rax = B + 8 * k * n
    movq    %rax, %r10                  # r10 = &B[k][0]

    # rax = A + 8 * (k * m + i)
    movq    %r11, %rax
    imulq   %rdi, %rax                  # rax = k * m
    addq    %r9, %rax                   # rax = k * m + i
    shlq    $3, %rax                    # rax = 8 * (k * m + i)
    addq    %rdx, %rax                  # rax = &A[k][i]

    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2           # ymm2 = A[k][i] broadcast

    # Vector loop over j: 0 .. r12-1 step 4
    xorq    %rbx, %rbx
    testq   %r12, %r12
    je      .L_vec_loop_end
.L_vec_loop:
    vmovupd (%r8,%rbx,8), %ymm3         # load B[i][j:j+4]
    vmovupd (%r10,%rbx,8), %ymm4        # load B[k][j:j+4]
    vmulpd  %ymm2, %ymm4, %ymm4         # ymm4 *= A[k][i]
    vaddpd  %ymm4, %ymm3, %ymm3         # ymm3 += ymm4
    vmovupd %ymm3, (%r8,%rbx,8)         # store B[i][j:j+4]
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .L_vec_loop
.L_vec_loop_end:

    # Scalar tail j = r12 .. n-1
    movq    %r12, %rbx
    cmpq    %rsi, %rbx
    jge     .L_scalar_loop_end
.L_scalar_loop:
    vmovsd  (%r8,%rbx,8), %xmm3         # B[i][j]
    vmovsd  (%r10,%rbx,8), %xmm4        # B[k][j]
    vmulsd  %xmm2, %xmm4, %xmm4         # xmm4 *= A[k][i]
    vaddsd  %xmm4, %xmm3, %xmm3         # xmm3 += xmm4
    vmovsd  %xmm3, (%r8,%rbx,8)         # B[i][j] = xmm3
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .L_scalar_loop
.L_scalar_loop_end:

    incq    %r11
    cmpq    %rdi, %r11
    jl      .L_k_loop

.L_k_loop_end:
    # Scale row i by alpha
    xorq    %rbx, %rbx
    testq   %r12, %r12
    je      .L_scale_vec_end
.L_scale_vec_loop:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .L_scale_vec_loop
.L_scale_vec_end:

    movq    %r12, %rbx
    cmpq    %rsi, %rbx
    jge     .L_scale_scalar_end
.L_scale_scalar_loop:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .L_scale_scalar_loop
.L_scale_scalar_end:

    incq    %r9
    cmpq    %rdi, %r9
    jl      .L_i_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
.size trmm, .-trmm
