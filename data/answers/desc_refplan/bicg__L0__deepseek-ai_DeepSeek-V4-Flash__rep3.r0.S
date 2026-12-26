.globl bicg

.text

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r at 8(%rsp)
    # Load r into r10
    movq    8(%rsp), %r10      # r pointer

    # ---- Clear s array (m elements) ----
    xorl    %eax, %eax         # j = 0
    movq    %rdi, %r11         # r11 = m (used later for comparison)
    shrq    $2, %r11           # r11 = m / 4 (vector count)
    shlq    $2, %r11           # r11 = (m/4)*4 = floor(m/4)*4

    # Clear vector part (4 doubles at a time)
    vxorps  %ymm0, %ymm0, %ymm0
.Lclear_vector:
    cmpq    %rax, %r11
    jle     .Lclear_scalar_start
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vector

.Lclear_scalar_start:
    # Clear scalar tail
.Lclear_scalar:
    cmpq    %rax, %rdi
    jle     .Lclear_done
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- Main loop over rows i=0..n-1 ----
    # rdx = A row pointer, rsi = n (row count), r10 = r pointer, r8 = q pointer
    movq    %rsi, %rsi         # n row counter (already in rsi)

.Lrow_loop:
    testq   %rsi, %rsi
    jle     .Ldone             # if n <= 0, done

    # ymm2 = 0.0 (dot product accumulator)
    vxorps  %ymm2, %ymm2, %ymm2

    # Broadcast r[i] into ymm3
    vbroadcastsd (%r10), %ymm3

    # j = 0
    xorl    %eax, %eax

    # ---- Vector part (4 at a time) ----
.Lvec_loop:
    cmpq    %rax, %r11
    jle     .Lscalar_start

    # Load A[i][j..j+3] into ymm4
    vmovupd (%rdx,%rax,8), %ymm4

    # Load p[j..j+3] into ymm5
    vmovupd (%r9,%rax,8), %ymm5

    # ymm2 += A * p
    vmulpd  %ymm4, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # s[j..j+3] += A * r[i]
    vmulpd  %ymm4, %ymm3, %ymm0
    vmovupd (%rcx,%rax,8), %ymm5   # load current s
    vaddpd  %ymm0, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)   # store back

    addq    $4, %rax
    jmp     .Lvec_loop

.Lscalar_start:
    # ---- Reduce ymm2 to scalar (sum of 4 doubles) ----
    vperm2f128 $1, %ymm2, %ymm2, %ymm1   # high half to ymm1
    vaddpd  %ymm1, %ymm2, %ymm2          # now ymm2 has sums in low 128 and high 128
    vmovapd %ymm2, %xmm0                 # low 128
    vmovapd %xmm0, %xmm1                 # copy
    vmovhlps %xmm0, %xmm1, %xmm0         # get high 64 bits of xmm0 into xmm0 low
    vaddsd  %xmm0, %xmm1, %xmm0          # scalar sum in xmm0

    # Store q[i] = sum
    movsd   %xmm0, (%r8)

    # ---- Scalar tail (j from r11 to m-1) ----
.Lscalar_tail:
    cmpq    %rax, %rdi
    jle     .Lrow_done

    # Load A[i][j]
    movsd   (%rdx,%rax,8), %xmm4

    # s[j] += A[i][j] * r[i]
    mulsd   %xmm3, %xmm4
    movsd   (%rcx,%rax,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rcx,%rax,8)

    # q[i] += A[i][j] * p[j]
    movsd   (%rdx,%rax,8), %xmm4
    mulsd   (%r9,%rax,8), %xmm4
    addsd   %xmm4, %xmm0

    incq    %rax
    jmp     .Lscalar_tail

.Lrow_done:
    # Store q[i] after scalar tail (we had partial in scalar loop)
    movsd   %xmm0, (%r8)

    # Advance pointers and counters
    # A += m*8
    movq    %rdi, %rax             # m
    shlq    $3, %rax               # m*8
    addq    %rax, %rdx             # A += m*8
    addq    $8, %r10               # r++
    addq    $8, %r8                # q++
    decq    %rsi                   # n--
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
