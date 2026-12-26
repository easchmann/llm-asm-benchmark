.globl bicg
.text

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
    movq    8(%rsp), %r10          # r10 = pointer to r array

    # Save original m, n for later use
    movq    %rdi, %r11              # r11 = m (preserved for inner loops)
    movq    %rsi, %rax              # rax = n (rows remaining)

    # ---------- Clear s (m elements) ----------
    xorps   %xmm0, %xmm0
    xorl    %edi, %edi              # j = 0
.Lclear_s:
    cmpq    %r11, %rdi
    jge     .Lclear_done
    movsd   %xmm0, (%rcx,%rdi,8)
    incq    %rdi
    jmp     .Lclear_s
.Lclear_done:

    # ---------- Main row loop ----------
    # rdx = A (row pointer), r10 = r pointer, r8 = q pointer
    # r11 = m, rax = n (rows left)
    # rcx = s pointer (constant)
    # r9 = p pointer (constant)

.Lrow_loop:
    testq   %rax, %rax
    jz      .Ldone

    # acc = 0
    vxorpd  %ymm2, %ymm2, %ymm2

    # broadcast r[i]
    vbroadcastsd (%r10), %ymm3

    # Compute m & ~3 for vector part
    movq    %r11, %rdi
    andq    $-4, %rdi               # rdi = vector_count

    # Vector loop: j = 0 to rdi-1
    xorl    %esi, %esi              # esi = j
    testq   %rdi, %rdi
    jz      .Lscalar_tail

.Lvector_loop:
    # Load A[i][j..j+3]
    vmovupd (%rdx,%rsi,8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9,%rsi,8), %ymm5
    # acc += A * p
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    # s[j..j+3] += A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm5
    vmovupd (%rcx,%rsi,8), %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rsi,8)

    addq    $4, %rsi
    cmpq    %rdi, %rsi
    jb      .Lvector_loop

.Lscalar_tail:
    # Scalar tail: j = rsi to m-1
    cmpq    %r11, %rsi
    jge     .Lreduce

.Lscalar_loop:
    # Load A[i][j]
    movsd   (%rdx,%rsi,8), %xmm4
    # acc += A * p[j]
    movsd   (%r9,%rsi,8), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    # s[j] += A * r[i]
    mulsd   %xmm3, %xmm4
    movsd   (%rcx,%rsi,8), %xmm1
    addsd   %xmm4, %xmm1
    movsd   %xmm1, (%rcx,%rsi,8)

    incq    %rsi
    cmpq    %r11, %rsi
    jl      .Lscalar_loop

.Lreduce:
    # Reduce ymm2 (4 doubles) to scalar
    # ymm2 = [a, b, c, d]
    vextractf128 $1, %ymm2, %xmm0   # xmm0 = [c, d]
    vaddpd  %xmm0, %xmm2, %xmm0     # xmm0 = [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [a+c+b+d, a+c+b+d]
    movsd   %xmm0, (%r8)           # q[i] = a+b+c+d

    # Advance pointers: A += m*8, r++, q++
    leaq    (,%r11,8), %rsi
    addq    %rsi, %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rax
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
