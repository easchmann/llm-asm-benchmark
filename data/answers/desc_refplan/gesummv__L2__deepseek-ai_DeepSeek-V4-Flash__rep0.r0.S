    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: n in rdi, alpha in xmm0, beta in xmm1,
    # A in rsi, B in rdx, tmp in rcx, x in r8, y in r9

    # Compute rax = n & -4  (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax       # rax = number of vector columns

    # Compute stride for row advance: 8 * n
    leaq    (%rdi,%rdi,8), %r10   # r10 = 9*n (temporary)
    shlq    $3, %r10              # r10 = 72*n (oops, wrong)
    # Let's fix: stride = n * 8
    movq    %rdi, %r11
    shlq    $3, %r11              # r11 = 8*n  (stride)

    # r10 = row index i
    xorq    %r10, %r10

.Lrow_loop:
    cmpq    %rdi, %r10
    jae     .Ldone

    # Clear accumulators ymm2 (A) and ymm3 (B)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Vector part
    xorq    %r11, %r11          # j = 0
    cmpq    %rax, %r11
    jge     .Lscalar_start

.Lvector_loop:
    # Load x[j..j+3] into ymm4
    vmovupd (%r8,%r11,8), %ymm4

    # A[i][j..j+3] * x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # B[i][j..j+3] * x[j..j+3]
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvector_loop

.Lscalar_start:
    # Reduce ymm2 to scalar in xmm2, ymm3 to scalar in xmm3
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2   # now xmm2 has A-sum

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3   # now xmm3 has B-sum

    # Scalar tail (j from rax to n-1)
    movq    %rax, %r11
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore

    # A[i][j] * x[j]
    movq    (%rsi,%r11,8), %xmm4
    mulsd   (%r8,%r11,8), %xmm4
    addsd   %xmm4, %xmm2

    # B[i][j] * x[j]
    movq    (%rdx,%r11,8), %xmm4
    mulsd   (%r8,%r11,8), %xmm4
    addsd   %xmm4, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    # tmp[i] = A-sum
    movsd   %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * A-sum + beta * B-sum
    vmovsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4   # alpha * A
    vmovsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5   # beta * B
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9,%r10,8)

    # Advance row pointers
    addq    %r11, %rsi            # r11 is now n (from scalar loop)
    addq    %r11, %rdx

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
