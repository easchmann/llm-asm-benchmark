.globl bicg
.text

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
    movq 8(%rsp), %r10      # r pointer (argument 7)

    # Use only caller-saved registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # We may clobber r11 freely since it is caller-saved.
    # We keep:
    #   rdi = m (original)
    #   rsi = n (row count)
    #   rdx = A (current row pointer)
    #   rcx = s (start of s, used for indexing)
    #   r8  = q (current q pointer)
    #   r9  = p (fixed)
    #   r10 = r (current r pointer)
    #   r11 = m rounded down to multiple of 4 (vector limit)
    #   rax = loop index j

    # Compute r11 = m & ~3 for vector part
    movq %rdi, %r11
    andq $-4, %r11

    # Clear s: vector part (4 doubles = 32 bytes)
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Lclear_s_vec:
    cmpq %r11, %rax
    jae .Lclear_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq $4, %rax
    jmp .Lclear_s_vec

.Lclear_s_scalar:
    cmpq %rdi, %rax
    jae .Lclear_done
    movsd %xmm0, (%rcx,%rax,8)
    incq %rax
    jmp .Lclear_s_scalar
.Lclear_done:

    # Main row loop
.Lrow_loop:
    testq %rsi, %rsi
    jz .Ldone

    # zero dot accumulator ymm2
    vxorpd %ymm2, %ymm2, %ymm2

    # broadcast r[i] into ymm3
    vbroadcastsd (%r10), %ymm3

    # j=0 vector part
    xorl %eax, %eax
    cmpq %r11, %rax
    jae .Lscalar_part

.Lvec_loop:
    # Load A[i][j..j+3] into ymm4
    vmovupd (%rdx,%rax,8), %ymm4

    # Load p[j..j+3] into ymm5
    vmovupd (%r9,%rax,8), %ymm5

    # dot: ymm2 += A*p
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd %ymm3, %ymm4, %ymm6
    vmovupd (%rcx,%rax,8), %ymm7
    vaddpd %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)

    addq $4, %rax
    cmpq %r11, %rax
    jb .Lvec_loop

.Lscalar_part:
    # Reduce ymm2 to scalar in xmm0
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm0, %xmm2, %xmm0
    vmovapd %xmm0, %xmm1
    vunpckhpd %xmm1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    # scalar tail
.Ltail:
    cmpq %rdi, %rax
    jae .Lstore_q

    movsd (%rdx,%rax,8), %xmm1
    mulsd (%r9,%rax,8), %xmm1
    addsd %xmm1, %xmm0

    movsd (%rdx,%rax,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd (%rcx,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rcx,%rax,8)

    incq %rax
    jmp .Ltail

.Lstore_q:
    movsd %xmm0, (%r8)

    # advance pointers
    leaq (%rdx,%rdi,8), %rdx   # A += m*8
    addq $8, %r10              # r++
    addq $8, %r8               # q++
    decq %rsi
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
