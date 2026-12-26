    .text
    .globl bicg
    .type bicg, @function

bicg:
    movq    8(%rsp), %r10          # r = seventh arg

    # Clear s (m doubles) with zeros
    movq    %rdi, %rax             # rax = m
    movq    %rax, %r11
    andq    $-4, %r11              # r11 = m & -4

    xorl    %eax, %eax             # j = 0
    vpxor   %ymm0, %ymm0, %ymm0
.Lclear_vec:
    cmpq    %r11, %rax
    jae     .Lclear_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vec

.Lclear_scalar:
    cmpq    %rdi, %rax
    jae     .Lclear_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar

.Lclear_done:

    # Precompute row stride in bytes: 8*m, store in r11
    movq    %rdi, %r11
    shlq    $3, %r11               # r11 = 8*m

    # rdx = current row pointer (starts at A)
    # rsi = remaining rows (n)
    # r8  = q pointer (advances)
    # r10 = r pointer (advances)
    # rcx = s (fixed)
    # r9  = p (fixed)
    # rdi = m (fixed)
    # rax = column index
    # r11 = row stride

.Lrow_loop:
    testq   %rsi, %rsi
    jz      .Ldone

    vpxor   %ymm2, %ymm2, %ymm2        # accumulator for dot(p,row)
    vbroadcastsd (%r10), %ymm3         # r[i]

    # vector part : j = 0 .. r11/8 - 1  (but r11 is stride bytes, so count = m)
    movq    %rdi, %r11
    andq    $-4, %r11                  # vector count (m & -4)

    xorl    %eax, %eax
    cmpq    %r11, %rax
    jae     .Lscalar

.Lvec_loop:
    vmovupd (%rdx,%rax,8), %ymm4       # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5        # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%rax,8), %ymm5       # A[i][j..j+3] again
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvec_loop

.Lscalar:
    # horizontal sum of ymm2 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovapd %xmm2, %xmm0

    # scalar tail
.Lscalar_loop:
    cmpq    %rdi, %rax
    jae     .Lstore_q

    movsd   (%rdx,%rax,8), %xmm1       # A[i][j]
    movsd   (%r9,%rax,8), %xmm2        # p[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movsd   (%rdx,%rax,8), %xmm1       # A[i][j]
    mulsd   %xmm3, %xmm1               # * r[i]
    addsd   (%rcx,%rax,8), %xmm1
    movsd   %xmm1, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop

.Lstore_q:
    movsd   %xmm0, (%r8)               # q[i] = dot

    # advance: A += rowstride, q += 8, r += 8, --n
    movq    %rdi, %r11
    shlq    $3, %r11                   # rowstride = 8*m
    addq    %r11, %rdx
    addq    $8, %r8
    addq    $8, %r10
    decq    %rsi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size bicg, .-bicg
