.text
.globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, 
#           const double *p, const double *r)
bicg:
    # Load r pointer (7th argument at 8(%rsp))
    movq    8(%rsp), %r10

    # Save m and n (for convenience)
    # rdi = m, rsi = n

    # Clear s: vector part (4 doubles at a time)
    movq    %rdi, %r11
    andq    $-4, %r11           # r11 = m & ~3 (multiple of 4)

    xorl    %eax, %eax
.clear_s_vec:
    cmpq    %r11, %rax
    jge     .clear_s_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .clear_s_vec

.clear_s_scalar:
    cmpq    %rdi, %rax
    jge     .s_cleared
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .clear_s_scalar

.s_cleared:
    # rsi = n (remain rows)
    # rdx = current row pointer (A)

.row_loop:
    testq   %rsi, %rsi
    jz      .done

    # Broadcast r[i] into ymm3
    vbroadcastsd (%r10), %ymm3

    # Clear ymm2 for dot product
    vxorpd  %ymm2, %ymm2, %ymm2

    # Initialize column index
    xorl    %eax, %eax

    # Vector part: j from 0 to r11-1, step 4
.vec_part:
    cmpq    %r11, %rax
    jge     .vec_done

    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4

    # Multiply by p[j..j+3] and add to dot product
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # Multiply by r[i] and add to s[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .vec_part

.vec_done:
    # Reduce ymm2 to scalar in xmm0 (lower lane used as the sum)
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm0      # xmm0 = low128 + high128
    vpermilpd $1, %xmm0, %xmm1       # xmm1 = swapped lanes of xmm0
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0 = sum of the two doubles

    # If scalar tail, move the reduced result into xmm2 as starting value
    cmpq    %rdi, %rax
    jge     .store_q
    vmovsd  %xmm0, %xmm2, %xmm2      # xmm2 = reduced dot so far
    jmp     .scalar_part

.store_q:
    # No scalar tail: store reduced directly
    vmovsd  %xmm0, (%r8)
    jmp     .row_done

.scalar_part:
    cmpq    %rdi, %rax
    jge     .store_q_scalar

    # Scalar operations
    vmovsd  (%rdx,%rax,8), %xmm4     # A[i][j]
    vmovsd  (%r9,%rax,8), %xmm5      # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2      # dot product update

    # s[j] += A[i][j] * r[i]
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)

    incq    %rax
    jmp     .scalar_part

.store_q_scalar:
    vmovsd  %xmm2, (%r8)

.row_done:
    # Advance pointers
    leaq    (%rdx,%rdi,8), %rdx   # A += 8*m
    addq    $8, %r10              # r++
    addq    $8, %r8               # q++
    decq    %rsi
    jmp     .row_loop

.done:
    vzeroupper
    ret
