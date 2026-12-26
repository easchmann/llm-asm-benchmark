    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Arguments (System V AMD64):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha/beta into xmm registers that survive the loop
    movsd   %xmm0, %xmm8      # alpha
    movsd   %xmm1, %xmm9      # beta

    xorq    %r10, %r10        # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Lcleanup

    xorpd   %xmm2, %xmm2      # tmp sum
    xorpd   %xmm3, %xmm3      # y sum

    # compute row offset: i*n
    movq    %r10, %rax
    imulq   %rdi, %rax        # rax = i*n

    leaq    (%rsi,%rax,8), %r12   # A row pointer
    leaq    (%rdx,%rax,8), %r13   # B row pointer

    # SIMD loop, process 4 doubles at a time with AVX
    movq    %rdi, %rax
    shrq    $2, %rax
    shlq    $2, %rax          # rax = n rounded down to multiple of 4
    movq    %rax, %r15        # limit for vector loop

    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator for tmp
    vxorpd  %ymm5, %ymm5, %ymm5   # accumulator for y

    xorq    %r11, %r11
.Lvec_loop:
    cmpq    %r15, %r11
    jge     .Lvec_done

    vmovupd (%r12,%r11,8), %ymm6   # A[i][j..j+3]
    vmovupd (%r13,%r11,8), %ymm7   # B[i][j..j+3]
    vmovupd (%r8,%r11,8), %ymm0    # x[j..j+3]

    vmulpd  %ymm6, %ymm0, %ymm6
    vmulpd  %ymm7, %ymm0, %ymm7

    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm5, %ymm5

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm4 into xmm2, ymm5 into xmm3
    vextractf128 $1, %ymm4, %xmm0
    vextractf128 $1, %ymm5, %xmm1
    vaddpd  %xmm0, %xmm4, %xmm4
    vaddpd  %xmm1, %xmm5, %xmm5
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm5, %xmm5, %xmm5
    movapd  %xmm4, %xmm2
    movapd  %xmm5, %xmm3

    # scalar tail loop
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lrow_done

    movsd   (%r12,%r11,8), %xmm4   # A[i][j]
    movsd   (%r13,%r11,8), %xmm5   # B[i][j]
    movsd   (%r8,%r11,8), %xmm6    # x[j]

    mulsd   %xmm6, %xmm4
    mulsd   %xmm6, %xmm5

    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_done:
    # tmp[i] = xmm2
    movsd   %xmm2, (%rcx,%r10,8)

    # y[i] = alpha*tmp[i] + beta*yval(xmm3)
    movsd   %xmm2, %xmm0
    mulsd   %xmm8, %xmm0      # alpha * tmp[i]

    movsd   %xmm3, %xmm1
    mulsd   %xmm9, %xmm1      # beta * ysum

    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Lcleanup:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret
    .size gesummv, .-gesummv
