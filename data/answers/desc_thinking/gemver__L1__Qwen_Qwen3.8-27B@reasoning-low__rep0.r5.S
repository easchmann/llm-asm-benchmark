.text
.globl gemver
.type gemver, @function
.size gemver, .-gemver

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # System V AMD64 ABI argument mapping:
    # Integer/pointer: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2, r10=w, r11=x
    # SSE:             xmm0=alpha, xmm1=beta
    # Stack:           [orig_rsp+0]=y, [orig_rsp+8]=z
    # orig_rsp = rsp + 48 (pushes) + 16 (subq) = rsp + 64

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = A
    movq    %rdx, %r14        # r14 = u1
    movq    %rcx, %r15        # r15 = v1
    movq    64(%rsp), %rbx    # rbx = y
    movq    72(%rsp), %rcx    # rcx = z
    movsd   %xmm0, (%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)    # beta
    # r8 = u2, r9 = v2, r10 = w, r11 = x (kept in registers)

    # ============================================================
    # STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    testq   %r12, %r12
    jz      .Lend1
    movq    %r12, %rdi
.Ls1_outer:
    decq    %rdi
    # rsi = &A[i*n]
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rsi
    # Broadcast u1[i], u2[i]
    vbroadcastsd (%r14, %rdi, 8), %ymm6
    vbroadcastsd (%r8, %rdi, 8), %ymm7
    # Vector inner loop (4 doubles per iteration)
    movq    %r12, %rdx
    shrq    $2, %rdx
    xorq    %rax, %rax
    testq   %rdx, %rdx
    jz      .Ls1_scalar
.Ls1_vec:
    vmovupd (%r15, %rax, 8), %ymm0
    vmovupd (%r9, %rax, 8), %ymm1
    vmulpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd (%rsi, %rax, 8), %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    vmovupd %ymm0, (%rsi, %rax, 8)
    addq    $32, %rax
    decq    %rdx
    jnz     .Ls1_vec
.Ls1_scalar:
    movq    %r12, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Ls1_next
.Ls1_sloop:
    movsd   (%r15, %rax, 8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   (%r9, %rax, 8), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    addsd   (%rsi, %rax, 8), %xmm0
    movsd   %xmm0, (%rsi, %rax, 8)
    addq    $8, %rax
    decq    %rdx
    jnz     .Ls1_sloop
.Ls1_next:
    cmpq    $0, %rdi
    jne     .Ls1_outer
.Lend1:

    # ============================================================
    # STEP 2: x[i] += beta * sum_j A[j*n + i] * y[j]
    # ============================================================
    testq   %r12, %r12
    jz      .Lend2
    movq    %r12, %rdi
.Ls2_outer:
    decq    %rdi
    leaq    (%r13, %rdi, 8), %rsi
    movq    %r12, %rax
    salq    $3, %rax
    movq    %rbx, %rdx
    movq    %r12, %rbp
    xorpd   %xmm0, %xmm0
.Ls2_inner:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    %rax, %rsi
    addq    $8, %rdx
    decq    %rbp
    jnz     .Ls2_inner
    mulsd   8(%rsp), %xmm0
    leaq    (%r11, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    cmpq    $0, %rdi
    jne     .Ls2_outer
.Lend2:

    # ============================================================
    # STEP 3: x[i] += z[i]
    # ============================================================
    testq   %r12, %r12
    jz      .Lend3
    movq    %r12, %rdx
    shrq    $2, %rdx
    xorq    %rax, %rax
    testq   %rdx, %rdx
    jz      .Ls3_scalar
.Ls3_vec:
    vmovupd (%r11, %rax, 8), %ymm0
    vmovupd (%rcx, %rax, 8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r11, %rax, 8)
    addq    $32, %rax
    decq    %rdx
    jnz     .Ls3_vec
.Ls3_scalar:
    movq    %r12, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Lend3
.Ls3_sloop:
    addsd   (%rcx, %rax, 8), (%r11, %rax, 8)
    addq    $8, %rax
    decq    %rdx
    jnz     .Ls3_sloop
.Lend3:

    # ============================================================
    # STEP 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    testq   %r12, %r12
    jz      .Lend4
    movq    %r12, %rdi
.Ls4_outer:
    decq    %rdi
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rsi
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %r12, %rdx
    shrq    $4, %rdx
    xorq    %rax, %rax
    testq   %rdx, %rdx
    jz      .Ls4_scalar
.Ls4_vec:
    vmovupd     (%rsi, %rax, 8), %ymm4
    vmovupd     (%r11, %rax, 8), %ymm5
    vmulpd      %ymm4, %ymm5, %ymm4
    vaddpd      %ymm4, %ymm0, %ymm0
    vmovupd  32(%rsi, %rax, 8), %ymm4
    vmovupd  32(%r11, %rax, 8), %ymm5
    vmulpd    %ymm4, %ymm5, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1
    vmovupd  64(%rsi, %rax, 8), %ymm4
    vmovupd  64(%r11, %rax, 8), %ymm5
    vmulpd    %ymm4, %ymm5, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2
    vmovupd  96(%rsi, %rax, 8), %ymm4
    vmovupd  96(%r11, %rax, 8), %ymm5
    vmulpd    %ymm4, %ymm5, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3
    addq    $128, %rax
    decq    %rdx
    jnz     .Ls4_vec
.Ls4_scalar:
    movq    %r12, %rdx
    andq    $15, %rdx
    testq   %rdx, %rdx
    jz      .Ls4_reduce
.Ls4_sloop:
    movsd   (%rsi, %rax, 8), %xmm4
    mulsd   (%r11, %rax, 8), %xmm4
    addsd   %xmm4, %xmm0
    addq    $8, %rax
    decq    %rdx
    jnz     .Ls4_sloop
.Ls4_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movq    %xmm0, %xmm1
    pslldq  $8, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   (%rsp), %xmm0
    leaq    (%r10, %rdi, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    cmpq    $0, %rdi
    jne     .Ls4_outer
.Lend4:

    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .note.GNU-stack,"",@progbits
