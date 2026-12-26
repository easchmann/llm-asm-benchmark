.globl bicg
.text

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
    pushq %rbp              # keep stack aligned maybe (optional)
    movq %rsp, %rbp

    movq 8(%rbp), %r10      # r pointer (argument 7)

    # Clear s vector (m doubles)
    xorl %eax, %eax
    movq %rdi, %rcx         # rcx = m (we'll rewrite s pointer usage)
    movq %rcx, %r11         # copy m
    andq $-4, %r11          # r11 = m & ~3 (bytes? actually m count)
    # Actually we want element count, so r11 = m rounded down to multiple of 4

    # Use r12 to store s pointer because rcx will be reused later
    movq %rcx, %r12         # r12 = m
    movq %rdi, %r13         # r13 = m (copy)

    # pointer to s
    movq %rcx, %r14         # r14 = s (not needed)

    # Keep original s pointer in r14? Let's just use rcx for now
    # We'll acquire s pointer from the registers later

    # Actually, we need to keep s pointer. Let's just use rsi etc.

    # Re-map: let's just use registers carefully.
    # rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r
    # We will overwrite rsi for loop count, but that's fine.

    movq %rdi, %r11         # r11 = m (for vector count)
    andq $-4, %r11          # r11 = m & ~3 (element count multiple of 4)

    # Clear s: vector part (4 doubles = 32 bytes)
    xorpd %ymm0, %ymm0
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
    xorl %r12d, %r12d       # row index i = 0 (actually count rows)
    movq %rsi, %r13         # remaining rows = n

.Lrow_loop:
    testq %r13, %r13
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
    decq %r13
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbp
    ret
