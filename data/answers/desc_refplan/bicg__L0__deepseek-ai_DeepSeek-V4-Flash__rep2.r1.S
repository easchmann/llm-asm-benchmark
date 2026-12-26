.globl bicg
.text

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
    movq    8(%rsp), %r10          # r10 = r pointer

    # ---------- Clear s (m elements) ----------
    xorl    %eax, %eax              # i = 0
    xorps   %xmm0, %xmm0
.Lclear_s:
    cmpq    %rdi, %rax
    jge     .Lclear_done
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_s
.Lclear_done:

    # ---------- Main loop over rows ----------
    xorl    %eax, %eax              # row index i (for q and r)
    # We'll use:
    #   rdi = m (kept)
    #   rsi = n (rows left)
    #   rdx = current row pointer (advances)
    #   rcx = s (constant)
    #   r8  = q (advances)
    #   r9  = p (constant)
    #   r10 = r (advances)
    #   rax = j (column index)
    #   r11 = m & ~3 (vector count)
    #   ymm2 = acc for q[i]
    #   ymm3 = broadcast r[i]
    #   ymm4, ymm5 temp
    #   xmm0, xmm1, xmm6, xmm7 temp scalars

    movq    %rsi, %r11              # n rows left
    # rdx already points to A[0]

.Lrow_loop:
    testq   %r11, %r11
    jz      .Ldone

    # acc = 0
    vxorpd  %ymm2, %ymm2, %ymm2

    # broadcast r[i]
    vbroadcastsd (%r10), %ymm3

    # vector part: j = 0 .. r11-1 (r11 = m & ~3)
    xorl    %eax, %eax
    movq    %rdi, %r12
    andq    $-4, %r12               # r12 = m & ~3
    testq   %r12, %r12
    jz      .Lscalar_tail           # if m < 4 skip vector

.Lvector_loop:
    # load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    # acc += A * p
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    # s[j..j+3] += A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm5
    vmovupd (%rcx,%rax,8), %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lvector_loop

.Lscalar_tail:
    # scalar tail: j = rax .. m-1
    cmpq    %rdi, %rax
    jge     .Lstore_q

.Lscalar_loop:
    # load A[i][j] scalar
    movsd   (%rdx,%rax,8), %xmm4
    # acc += A * p
    movsd   (%r9,%rax,8), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    # s[j] += A * r[i]
    mulsd   %xmm3, %xmm4           # xmm4 = A * r[i]
    movsd   (%rcx,%rax,8), %xmm1
    addsd   %xmm4, %xmm1
    movsd   %xmm1, (%rcx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Lstore_q:
    # reduce ymm2 (two doubles) to scalar
    vextractf128 $1, %ymm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm0
    movsd   %xmm0, (%r8)           # q[i] = acc

    # advance pointers
    leaq    (,%rdi,8), %rax        # rax = m*8
    addq    %rax, %rdx             # A += m*8
    addq    $8, %r10               # r++
    addq    $8, %r8                # q++
    decq    %r11
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
