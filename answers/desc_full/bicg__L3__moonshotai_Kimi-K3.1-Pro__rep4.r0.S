.text
.globl bicg
.type bicg, @function
bicg:
    # arguments:
    #   rdi = m, rsi = n, rdx = A, rcx = s
    #   r8 = q, r9 = p, 8(%rsp) = r
    movq    8(%rsp), %r10

    # r11 = number of columns handled by the four-wide vector loop.
    movq    %rdi, %r11
    andq    $-4, %r11

    # Initialize all elements of s to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax

.Lzero_s_vector:
    cmpq    %r11, %rax
    jae     .Lzero_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_s_vector

.Lzero_s_scalar:
    cmpq    %rdi, %rax
    jae     .Lzero_s_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_s_scalar

.Lzero_s_done:
    # Each iteration processes one row i.  The same load of A[i,j]
    # contributes to both q[i] and s[j].
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulators for q[i]
    vbroadcastsd (%r10), %ymm4        # r[i] in all four lanes
    xorl    %eax, %eax                # j = 0

.Lrow_vector:
    cmpq    %r11, %rax
    jae     .Lreduce_q

    vmovupd (%rdx,%rax,8), %ymm1      # A[i,j..j+3]
    vmovupd (%r9,%rax,8), %ymm2       # p[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate q[i]

    vmovupd (%rcx,%rax,8), %ymm3      # old s[j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1       # A[i,j..j+3] * r[i]
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lrow_vector

.Lreduce_q:
    # Horizontally reduce the four q accumulators to xmm0[0].
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrow_scalar:
    cmpq    %rdi, %rax
    jae     .Lrow_done

    vmovsd  (%rdx,%rax,8), %xmm1      # A[i,j]
    vmovsd  (%r9,%rax,8), %xmm2       # p[j]
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0       # q[i] += A[i,j] * p[j]

    vmulsd  %xmm4, %xmm1, %xmm1       # A[i,j] * r[i]
    vmovsd  (%rcx,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)      # s[j] += A[i,j] * r[i]

    incq    %rax
    jmp     .Lrow_scalar

.Lrow_done:
    vmovsd  %xmm0, (%r8)              # store q[i]
    addq    $8, %r8
    addq    $8, %r10                  # advance to r[i+1]
    leaq    (%rdx,%rdi,8), %rdx       # advance A by one row
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits
