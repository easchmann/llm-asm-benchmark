    .file   "gemm.S"
    .globl  gemm
    .type   gemm, @function
    .text

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9
    subq    $160, %rsp
    movdqa  %xmm6,  0(%rsp)
    movdqa  %xmm7,  16(%rsp)
    movdqa  %xmm8,  32(%rsp)
    movdqa  %xmm9,  48(%rsp)
    movdqa  %xmm10, 64(%rsp)
    movdqa  %xmm11, 80(%rsp)
    movdqa  %xmm12, 96(%rsp)
    movdqa  %xmm13, 112(%rsp)
    movdqa  %xmm14, 128(%rsp)
    movdqa  %xmm15, 144(%rsp)

    # Save arguments into callee-saved / dedicated registers
    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %r12          # r12 = nj
    movq    %rdx, %r13          # r13 = nk
    # rcx = C, r8 = A, r9 = B (kept)

    # Precompute byte strides
    leaq    (,%r12,8), %r14     # r14 = nj * 8
    leaq    (,%r13,8), %rdi     # rdi = nk * 8

    # Broadcast scalar arguments into YMM
    vbroadcastsd %xmm0, %ymm15  # ymm15 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm14  # ymm14 = [beta,  beta,  beta,  beta]

    testq   %rbx, %rbx
    je      .Ldone

.Louter:
    # r15 = &A[i][0], r10 = &B[0][0] (B row for k=0)
    movq    %r8, %r15
    movq    %r9, %r10

    # ---- Scale C row i by beta ----
    movq    %rcx, %rax          # rax = C row pointer
    movq    %r12, %r11          # r11 = nj (remaining elements)
.Lscale_v:
    cmpq    $4, %r11
    jl      .Lscale_s
    vmovupd (%rax), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r11
    jmp     .Lscale_v
.Lscale_s:
    testq   %r11, %r11
    je      .Lk_check
.Lscale_s1:
    vmovsd  (%rax), %xmm0
    vmulpd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %r11
    jne     .Lscale_s1

    # ---- K loop ----
.Lk_check:
    testq   %r13, %r13
    je      .Lnext_i
    xorl    %edx, %edx          # k = 0

.Lk_body:
    # val = alpha * A[i][k]
    vmovsd  (%r15), %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [val, val, val, val]

    # J loop: C[i][j] += val * B[k][j]
    movq    %r12, %r11          # r11 = nj
    movq    %rcx, %rax          # rax = C row pointer
    movq    %r10, %rsi          # rsi = B row pointer

.Lj_v:
    cmpq    $4, %r11
    jl      .Lj_s
    vmovupd (%rsi), %ymm1       # ymm1 = B[k][j..j+3]
    vmovupd (%rax), %ymm2       # ymm2 = C[i][j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm1  # ymm1 = B * val
    vaddpd  %ymm1, %ymm2, %ymm2  # ymm2 = C + B*val
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    addq    $32, %rsi
    subq    $4, %r11
    jmp     .Lj_v
.Lj_s:
    testq   %r11, %r11
    je      .Lk_next
.Lj_s1:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rax), %xmm2
    vmulpd  %xmm1, %xmm0, %xmm1  # xmm1 = B * val
    vaddpd  %xmm1, %xmm2, %xmm2  # xmm2 = C + B*val
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %rsi
    decq    %r11
    jne     .Lj_s1

.Lk_next:
    addq    $8, %r15            # advance to A[i][k+1]
    addq    %r14, %r10          # advance to B row k+1
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lk_body

    # ---- Advance to next row i ----
.Lnext_i:
    addq    %r14, %rcx          # C row i+1
    addq    %rdi, %r8           # A row i+1
    decq    %rbx
    jne     .Louter

.Ldone:
    vzeroupper
    movdqa  0(%rsp),   %xmm6
    movdqa  16(%rsp),  %xmm7
    movdqa  32(%rsp),  %xmm8
    movdqa  48(%rsp),  %xmm9
    movdqa  64(%rsp),  %xmm10
    movdqa  80(%rsp),  %xmm11
    movdqa  96(%rsp),  %xmm12
    movdqa  112(%rsp), %xmm13
    movdqa  128(%rsp), %xmm14
    movdqa  144(%rsp), %xmm15
    addq    $160, %rsp
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
