.globl gesummv
.text
gesummv:
    # Arguments:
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

    # Save alpha, beta into xmm registers that survive (xmm0, xmm1 are caller-saved,
    # but we don't call anything, so it's fine to keep using xmm0/xmm1 directly)

    xorq    %r10, %r10        # i = 0

.Louter:
    xorpd   %xmm2, %xmm2      # tmp_acc = 0.0
    xorpd   %xmm3, %xmm3      # y_acc = 0.0
    xorq    %r11, %r11        # j = 0

    movq    %r10, %rax
    imulq   %rdi, %rax        # i*n
    leaq    (%rsi,%rax,8), %r12   # A + i*n  (row base for A)
    leaq    (%rdx,%rax,8), %r13   # B + i*n  (row base for B)

    movq    %rdi, %r14
    # process 4 doubles at a time with AVX if possible
    cmpq    $4, %rdi
    jl      .Lscalar_setup

    vxorpd  %ymm4, %ymm4, %ymm4   # tmp acc vector
    vxorpd  %ymm5, %ymm5, %ymm5   # y acc vector

    movq    %rdi, %rax
    andq    $-4, %rax            # n rounded down to multiple of 4
    xorq    %r11, %r11

.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done

    vmovupd (%r12,%r11,8), %ymm6      # A[i*n+j .. j+3]
    vmovupd (%r13,%r11,8), %ymm7      # B[i*n+j .. j+3]
    vmovupd (%r8,%r11,8), %ymm8       # x[j .. j+3]

    vmulpd  %ymm6, %ymm8, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4

    vmulpd  %ymm7, %ymm8, %ymm9
    vaddpd  %ymm9, %ymm5, %ymm5

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum of ymm4 into xmm2
    vextractf128 $1, %ymm4, %xmm10
    vextractf128 $1, %ymm5, %xmm11
    vaddpd  %xmm10, %xmm4, %xmm4
    vaddpd  %xmm11, %xmm5, %xmm5
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm4, %xmm2, %xmm2   # tmp_acc = sum
    vmovsd  %xmm5, %xmm3, %xmm3   # y_acc = sum

    vzeroupper

.Lscalar_setup:
    # continue scalar loop from r11 to n
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lrow_done

    movsd   (%r12,%r11,8), %xmm6   # A[i*n+j]
    movsd   (%r13,%r11,8), %xmm7   # B[i*n+j]
    movsd   (%r8,%r11,8), %xmm8    # x[j]

    mulsd   %xmm8, %xmm6
    addsd   %xmm6, %xmm2           # tmp_acc += A*x

    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm3           # y_acc += B*x

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_done:
    # tmp[i] = tmp_acc (not required to be checked, but store anyway)
    movsd   %xmm2, (%rcx,%r10,8)

    # y[i] = alpha*tmp_acc + beta*y_acc
    movsd   %xmm0, %xmm9           # alpha
    mulsd   %xmm2, %xmm9           # alpha*tmp_acc
    movsd   %xmm1, %xmm10          # beta
    mulsd   %xmm3, %xmm10          # beta*y_acc
    addsd   %xmm10, %xmm9
    movsd   %xmm9, (%r9,%r10,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

.Ldone:
    ret
