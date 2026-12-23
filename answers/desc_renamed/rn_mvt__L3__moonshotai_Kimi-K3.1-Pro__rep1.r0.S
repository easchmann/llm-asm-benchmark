    .text
    .globl cross_accumulate
    .type cross_accumulate, @function

cross_accumulate:
    # Arguments:
    #   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c

    testq   %rdx, %rdx
    jle     .Ldone

    # r11 = n rounded down to a multiple of four.
    movq    %rdx, %r11
    andq    $-4, %r11

    # r10 = current column j; rcx advances to K column j.
    xorl    %r10d, %r10d

.Lcolumn:
    # Broadcast b[j] and clear the vector dot-product accumulator.
    vbroadcastsd (%rdi,%r10,8), %ymm0
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax              # i = 0

    cmpq    %r11, %rax
    jae     .Lreduce_dot

.Lvector_loop:
    # Load four elements of column j.
    vmovupd (%rcx,%rax,8), %ymm1

    # u[i:i+4] += b[j] * K[j*n+i : j*n+i+4]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)

    # Accumulate four products for v[j].
    vmulpd  (%r9,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvector_loop

.Lreduce_dot:
    # Reduce the four dot-product lanes to xmm3[0].
    vextractf128 $1, %ymm3, %xmm1
    vaddpd  %xmm1, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    cmpq    %rdx, %rax
    jae     .Lstore_v

.Lscalar_tail:
    vmovsd  (%rcx,%rax,8), %xmm1

    # u[i] += b[j] * K[j*n+i]
    vmulsd  %xmm0, %xmm1, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)

    # dot += K[j*n+i] * c[i]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    incq    %rax
    cmpq    %rdx, %rax
    jb      .Lscalar_tail

.Lstore_v:
    vaddsd  (%rsi,%r10,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%r10,8)

    incq    %r10
    leaq    (%rcx,%rdx,8), %rcx      # Advance by n doubles.
    cmpq    %rdx, %r10
    jb      .Lcolumn

.Ldone:
    vzeroupper
    ret

    .size cross_accumulate, .-cross_accumulate
    .section .note.GNU-stack,"",@progbits
