    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    # xmm0=alpha, xmm1=beta
    # Preserve alpha and beta in xmm6, xmm7 (callee-saved)
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    # rax = n & -4  (largest multiple of 4 <= n)
    movq %rdi, %rax
    andq $-4, %rax

    xorl %r10d, %r10d          # row index i = 0

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    # Clear accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # A-acc
    vxorpd %ymm3, %ymm3, %ymm3   # B-acc

    cmpq $0, %rax
    je .Lscalar_part

    # Vector part: j=0..rax-1 step 4
    xorl %r11d, %r11d           # j = 0
.Lvector_loop:
    cmpq %rax, %r11
    jge .Lvector_done

    # Load x[j..j+3]
    vmovupd (%r8,%r11,8), %ymm4

    # A row[j..j+3] * x
    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # B row[j..j+3] * x
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $4, %r11
    jmp .Lvector_loop

.Lvector_done:
    # Reduce ymm2 and ymm3 to scalar in xmm2, xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3

    # horizontal add: low+high
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3

.Lscalar_part:
    # scalar remainder j = rax .. n-1
    cmpq %rdi, %rax
    jge .Lstore

    movq %rax, %r11            # j = rax
.Lscalar_loop:
    cmpq %rdi, %r11
    jge .Lstore

    vmovsd (%r8,%r11,8), %xmm4   # x[j]
    vmovsd (%rsi,%r11,8), %xmm5   # A[i][j]
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2   # A-acc scalar

    vmovsd (%rdx,%r11,8), %xmm5   # B[i][j]
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3   # B-acc scalar

    incq %r11
    jmp .Lscalar_loop

.Lstore:
    # tmp[i] = A-acc
    vmovsd %xmm2, (%rcx,%r10,8)

    # y[i] = alpha * A-acc + beta * B-acc
    # use vmovapd for register-to-register moves
    vmovapd %xmm6, %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovapd %xmm7, %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r10,8)

    # advance row pointers by n*8
    movq %rdi, %r11
    shlq $3, %r11
    addq %r11, %rsi
    addq %r11, %rdx

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv
