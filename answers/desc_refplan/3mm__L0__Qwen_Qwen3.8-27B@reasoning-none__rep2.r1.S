    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Args on stack after pushes:
    # 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    # Registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    movq  56(%rsp), %r10    # A
    movq  64(%rsp), %r11    # B
    movq  72(%rsp), %r12    # F
    movq  80(%rsp), %r13    # C
    movq  88(%rsp), %r14    # D
    movq  96(%rsp), %r15    # G

    # ============================================================
    # Product 1: E = A * B
    # E: ni x nj, A: ni x nk, B: nk x nj
    # p=ni, r=nk, q=nj
    # ============================================================
    xorl  %ebx, %ebx        # i = 0
    cmpq  %rdi, %rbx        # i < ni?
    jge   .Lp1_done

.Lp1_i:
    # Zero E[i][0..nj-1]
    movq  %rbx, %rax
    imulq %rsi, %rax        # rax = i * nj
    leaq  (%r9,%rax,8), %rcx  # rcx = &E[i][0]
    movq  %rsi, %rax        # rax = nj
    shrq  $2, %rax          # rax = nj/4
    testq %rax, %rax
    jz    .Lp1_zt
    vpxor %ymm0, %ymm0, %ymm0
    xorl  %r11d, %r11d
.Lp1_zv:
    vmovupd %ymm0, 32*(%rcx,%r11)
    incq  %r11
    cmpq  %rax, %r11
    jl    .Lp1_zv
.Lp1_zt:
    movq  %rsi, %rax
    andq  $3, %rax
    testq %rax, %rax
    jz    .Lp1_k
    xorl  %r11d, %r11d
    movsd (%rip + .LC0), %xmm1
.Lp1_zt2:
    movsd %xmm1, (%rcx,%r11,8)
    incq  %r11
    cmpq  %rax, %r11
    jl    .Lp1_zt2

    # Inner k loop
.Lp1_k:
    xorl  %r11d, %r11d     # k = 0
    cmpq  %rdx, %r11       # k < nk?
    jge   .Lp1_next_i

    # y = A[i][k]
    movq  %rbx, %rax
    imulq %rdx, %rax
    leaq  (%r10,%rax,8), %rax
    movsd (%rax,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Z row = B + k*nj
    movq  %r11, %rax
    imulq %rsi, %rax
    leaq  (%r11,%rax,8), %r14  # &B[k][0]

    # j loop: E[i][j] += y * B[k][j]
    movq  %rsi, %rax
    andq  $3, %rax          # tail = nj%4
    movq  %rsi, %r10
    shrq  $2, %r10          # vec_count = nj/4
    testq %r10, %r10
    jz    .Lp1_kt
    xorl  %r11d, %r11d
.Lp1_kv:
    vmovupd 32*(%r14,%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd 32*(%rcx,%r11), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32*(%rcx,%r11)
    incq  %r11
    cmpq  %r10, %r11
    jl    .Lp1_kv
.Lp1_kt:
    testq %rax, %rax
    jz    .Lp1_kd
    # tail scalar
    movq  %r10, %r11        # start index = vec_count * 4
    shlq  $2, %r11
.Lp1_kts:
    movsd (%r14,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    movsd (%rcx,%r11,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rcx,%r11,8)
    incq  %r11
    decq  %rax
    jnz   .Lp1_kts
.Lp1_kd:
    incq  %r11              # k++
    cmpq  %rdx, %r11
    jl    .Lp1_k

.Lp1_next_i:
    incq  %rbx              # i++
    cmpq  %rdi, %rbx
    jl    .Lp1_i
.Lp1_done:

    # ============================================================
    # Product 2: F = C * D
    # F: nj x nl, C: nj x nm, D: nm x nl
    # p=nj, r=nm, q=nl
    # ============================================================
    xorl  %ebx, %ebx        # i = 0
    cmpq  %rsi, %rbx
    jge   .Lp2_done

.Lp2_i:
    # Zero F[i][0..nl-1]
    movq  %rbx, %rax
    imulq %rcx, %rax        # i * nl
    leaq  (%r12,%rax,8), %rcx  # &F[i][0]
    movq  %rcx, %rax
    shrq  $2, %rax
    testq %rax, %rax
    jz    .Lp2_zt
    vpxor %ymm0, %ymm0, %ymm0
    xorl  %r11d, %r11d
.Lp2_zv:
    vmovupd %ymm0, 32*(%rcx,%r11)
    incq  %r11
    cmpq  %rax, %r11
    jl    .Lp2_zv
.Lp2_zt:
    movq  %rcx, %rax
    andq  $3, %rax
    testq %rax, %rax
    jz    .Lp2_k
    xorl  %r11d, %r11d
    movsd (%rip + .LC0), %xmm1
.Lp2_zt2:
    movsd %xmm1, (%rcx,%r11,8)
    incq  %r11
    cmpq  %rax, %r11
    jl    .Lp2_zt2

.Lp2_k:
    xorl  %r11d, %r11d     # k = 0
    cmpq  %r8, %r11        # k < nm?
    jge   .Lp2_next_i

    # y = C[i][k]
    movq  %rbx, %rax
    imulq %r8, %rax
    leaq  (%r13,%rax,8), %rax
    movsd (%rax,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Z row = D + k*nl
    movq  %r11, %rax
    imulq %rcx, %rax
    leaq  (%r14,%rax,8), %r14  # &D[k][0]

    # j loop: F[i][j] += y * D[k][j]
    movq  %rcx, %rax
    andq  $3, %rax
    movq  %rcx, %r10
    shrq  $2, %r10
    testq %r10, %r10
    jz    .Lp2_kt
    xorl  %r11d, %r11d
.Lp2_kv:
    vmovupd 32*(%r14,%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd 32*(%rcx,%r11), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32*(%rcx,%r11)
    incq  %r11
    cmpq  %r10, %r11
    jl    .Lp2_kv
.Lp2_kt:
    testq %rax, %rax
    jz    .Lp2_kd
    movq  %r10, %r11
    shlq  $2, %r11
.Lp2_kts:
    movsd (%r14,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    movsd (%rcx,%r11,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rcx,%r11,8)
    incq  %r11
    decq  %rax
    jnz   .Lp2_kts
.Lp2_kd:
    incq  %r11
    cmpq  %r8, %r11
    jl    .Lp2_k

.Lp2_next_i:
    incq  %rbx
    cmpq  %rsi, %rbx
    jl    .Lp2_i
.Lp2_done:

    # ============================================================
    # Product 3: G = E * F
    # G: ni x nl, E: ni x nj, F: nj x nl
    # p=ni, r=nj, q=nl
    # ============================================================
    xorl  %ebx, %ebx
    cmpq  %rdi, %rbx
    jge   .Lp3_done

.Lp3_i:
    # Zero G[i][0..nl-1]
    movq  %rbx, %rax
    imulq %rcx, %rax
    leaq  (%r15,%rax,8), %rcx  # &G[i][0]
    movq  %rcx, %rax
    shrq  $2, %rax
    testq %rax, %rax
    jz    .Lp3_zt
    vpxor %ymm0, %ymm0, %ymm0
    xorl  %r11d, %r11d
.Lp3_zv:
    vmovupd %ymm0, 32*(%rcx,%r11)
    incq  %r11
    cmpq  %rax, %r11
    jl    .Lp3_zv
.Lp3_zt:
    movq  %rcx, %rax
    andq  $3, %rax
    testq %rax, %rax
    jz    .Lp3_k
    xorl  %r11d, %r11d
    movsd (%rip + .LC0), %xmm1
.Lp3_zt2:
    movsd %xmm1, (%rcx,%r11,8)
    incq  %r11
    cmpq  %rax, %r11
    jl    .Lp3_zt2

.Lp3_k:
    xorl  %r11d, %r11d     # k = 0
    cmpq  %rsi, %r11       # k < nj?
    jge   .Lp3_next_i

    # y = E[i][k]
    movq  %rbx, %rax
    imulq %rsi, %rax
    leaq  (%r9,%rax,8), %rax
    movsd (%rax,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Z row = F + k*nl
    movq  %r11, %rax
    imulq %rcx, %rax
    leaq  (%r12,%rax,8), %r14  # &F[k][0]

    # j loop: G[i][j] += y * F[k][j]
    movq  %rcx, %rax
    andq  $3, %rax
    movq  %rcx, %r10
    shrq  $2, %r10
    testq %r10, %r10
    jz    .Lp3_kt
    xorl  %r11d, %r11d
.Lp3_kv:
    vmovupd 32*(%r14,%r11), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd 32*(%rcx,%r11), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32*(%rcx,%r11)
    incq  %r11
    cmpq  %r10, %r11
    jl    .Lp3_kv
.Lp3_kt:
    testq %rax, %rax
    jz    .Lp3_kd
    movq  %r10, %r11
    shlq  $2, %r11
.Lp3_kts:
    movsd (%r14,%r11,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    movsd (%rcx,%r11,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    movsd %xmm2, (%rcx,%r11,8)
    incq  %r11
    decq  %rax
    jnz   .Lp3_kts
.Lp3_kd:
    incq  %r11
    cmpq  %rsi, %r11
    jl    .Lp3_k

.Lp3_next_i:
    incq  %rbx
    cmpq  %rdi, %rbx
    jl    .Lp3_i
.Lp3_done:

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size mm3, .-mm3
    .section .rodata
    .LC0:
    .value .LC0, 0x0  # 0.0
    .section .note.GNU-stack,"",@progbits
