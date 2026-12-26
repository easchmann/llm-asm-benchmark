.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    movq    8(%rsp), %r10

    # r11 = m & -4 (vector loop limit)
    movq    %rdi, %r11
    andq    $-4, %r11

    # Clear s vector part (4 doubles at a time)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Lclear_s_vec:
    cmpq    %r11, %rax
    jge     .Lclear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_s_vec

.Lclear_s_scalar:
    cmpq    %rdi, %rax
    jge     .Lclear_s_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s_scalar

.Lclear_s_done:
    # Main loop over n rows
.Lrow_loop:
    testq   %rsi, %rsi
    jz      .Ldone

    # Accumulator for q[i]
    vxorpd  %ymm2, %ymm2, %ymm2
    # Broadcast r[i] to ymm3
    vbroadcastsd (%r10), %ymm3

    xorq    %rax, %rax

.Lvec_loop:
    cmpq    %r11, %rax
    jge     .Lscalar_loop

    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rax,8), %ymm6
    # ymm5 = A * p
    vmulpd  %ymm4, %ymm6, %ymm5
    # Accumulate to q dot product
    vaddpd  %ymm5, %ymm2, %ymm2
    # ymm5 = A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm5
    # Load s[j..j+3]
    vmovupd (%rcx,%rax,8), %ymm7
    # s += A * r[i]
    vaddpd  %ymm5, %ymm7, %ymm7
    # Store s
    vmovupd %ymm7, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    # Horizontal reduction of ymm2 -> xmm2 (sum of 4 doubles)
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.Lscalar_inner:
    cmpq    %rdi, %rax
    jge     .Lstore_q

    # Load A[i][j]
    vmovsd  (%rdx,%rax,8), %xmm4
    # Multiply by p[j]
    vmulsd  (%r9,%rax,8), %xmm4, %xmm5
    # Accumulate to q
    vaddsd  %xmm5, %xmm2, %xmm2
    # Multiply by r[i] (low 64 of xmm3)
    vmulsd  %xmm3, %xmm4, %xmm4
    # s[j] += A[i][j] * r[i]
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscalar_inner

.Lstore_q:
    vmovsd  %xmm2, (%r8)

    # Advance pointers to next row
    leaq    (%rdx,%rdi,8), %rdx   # A += m * 8
    addq    $8, %r10              # r++
    addq    $8, %r8               # q++
    decq    %rsi
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    ret

.size bicg, .-bicg
