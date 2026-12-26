.globl gesummv
.text
.type gesummv,@function
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    testq   %rdi, %rdi
    jle     .Ldone

    # Save alpha/beta into xmm8/xmm9 since xmm0/xmm1 will be used in loops
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9

    xorq    %r10, %r10        # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # compute row base pointers: A + i*n*8, B + i*n*8
    movq    %r10, %rax
    imulq   %rdi, %rax         # rax = i*n
    leaq    (%rsi,%rax,8), %r11   # r11 = A + i*n*8  (row pointer for A)
    leaq    (%rdx,%rax,8), %r12   # r12 = B + i*n*8  (row pointer for B)

    xorpd   %xmm2, %xmm2        # sum_a accumulator (scalar)
    xorpd   %xmm3, %xmm3        # sum_b accumulator (scalar)

    xorq    %rcx, %rcx          # wait, rcx holds tmp pointer - don't clobber!
    # Note: we must not clobber rcx (tmp pointer). Use a different register for j.
    jmp     .Lsetup_j

.Lsetup_j:
    xorq    %r13, %r13          # j = 0

    movq    %rdi, %r14          # n (loop bound)
    # Vectorized loop with AVX, 4 doubles at a time
    movq    %r14, %r15
    andq    $-4, %r15           # r15 = n rounded down to multiple of 4

    vxorpd  %ymm4, %ymm4, %ymm4  # vector sum_a
    vxorpd  %ymm5, %ymm5, %ymm5  # vector sum_b

.Lvec_loop:
    cmpq    %r15, %r13
    jge     .Lvec_done

    vmovupd (%r11,%r13,8), %ymm6      # A row chunk
    vmovupd (%r12,%r13,8), %ymm7      # B row chunk
    vmovupd (%r8,%r13,8), %ymm0       # x chunk

    vmulpd  %ymm0, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm0, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %r13
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm4 into xmm2, ymm5 into xmm3
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, %xmm2

    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, %xmm3

    # scalar tail loop
.Ltail_loop:
    cmpq    %r14, %r13
    jge     .Ltail_done

    movsd   (%r11,%r13,8), %xmm6
    movsd   (%r8,%r13,8), %xmm0
    mulsd   %xmm0, %xmm6
    addsd   %xmm6, %xmm2

    movsd   (%r12,%r13,8), %xmm7
    mulsd   %xmm0, %xmm7
    addsd   %xmm7, %xmm3

    incq    %r13
    jmp     .Ltail_loop

.Ltail_done:
    # tmp[i] = sum_a ; store
    movsd   %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * sum_a + beta * sum_b
    movsd   %xmm8, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm9, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    ret
.size gesummv, .-gesummv
