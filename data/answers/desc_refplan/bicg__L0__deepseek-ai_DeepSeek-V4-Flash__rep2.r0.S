.globl bicg
.text

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
    movq    8(%rsp), %r10          # r10 = r pointer

    # Zero s vector (m elements)
    xorl    %eax, %eax
    movq    %rdi, %r11             # r11 = m
    andq    $-4, %r11              # r11 = m & ~3 (vector count)

    # Vector clear s
    xorps   %xmm0, %xmm0
    vzeroall                     # zero all ymm registers for safety (but only ymm0 used here)
    # Actually we'll just use ymm6 as zero
    vpxor   %ymm6, %ymm6, %ymm6
    cmpq    $4, %rdi
    jb      .Lclear_s_scalar

    movq    %rcx, %r12            # save s pointer for loop counter
    xorl    %eax, %eax
.Lclear_s_vec:
    vmovups %ymm6, (%rcx,%rax)
    addq    $32, %rax
    cmpq    %r11, %rax
    jb      .Lclear_s_vec

.Lclear_s_scalar:
    movq    %rcx, %r12            # pointer to s
    movq    %rdi, %r13            # m
    cmpq    %r11, %r13
    jbe     .Lclear_done
    movq    %r11, %rax
.Lclear_s_tail:
    movl    $0, (%r12,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jb      .Lclear_s_tail
.Lclear_done:

    # Main loop over rows
    movq    %rsi, %r14            # row count (n)
    movq    %rdx, %r15            # row pointer (A current position)
    movq    %r10, %r13            # r pointer
    movq    %r8, %r12             # q pointer

.Lrow_loop:
    testq   %r14, %r14
    jz      .Ldone

    vxorps  %ymm2, %ymm2, %ymm2   # dot product accumulator = 0
    vbroadcastsd (%r13), %ymm3    # broadcast r[i]

    # Vector loop over columns
    movq    %rdi, %rax            # j = 0
    cmpq    $4, %rdi
    jb      .Lscalar_loop

.Lvector_loop:
    vmovupd (%r15,%rax,8), %ymm4           # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5            # p[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2            # acc += A*p

    vmulpd  %ymm4, %ymm3, %ymm5            # A * r[i]
    vmovupd (%rcx,%rax,8), %ymm1           # s[j..j+3]
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)           # store s

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rax
    jae     .Lcompute_q

    vmovupd (%r15,%rax,8), %xmm4           # load A[i][j] (scalar in low double)
    vmovupd (%r9,%rax,8), %xmm5            # p[j]
    vmulpd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2            # acc += A*p (low part)

    vmulpd  %xmm4, %xmm3, %xmm5            # A * r[i]
    vmovupd (%rcx,%rax,8), %xmm1
    vaddpd  %xmm5, %xmm1, %xmm1
    vmovupd %xmm1, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop

.Lcompute_q:
    # Reduce ymm2 (2 doubles) to scalar
    vextractf128 $1, %ymm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm0
    vmovsd  %xmm0, (%r12)        # q[i] = acc

    # Advance pointers
    imulq   $8, %rdi, %rax
    addq    %rax, %r15           # A += m*8
    addq    $8, %r13             # r++
    addq    $8, %r12             # q++
    decq    %r14
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
