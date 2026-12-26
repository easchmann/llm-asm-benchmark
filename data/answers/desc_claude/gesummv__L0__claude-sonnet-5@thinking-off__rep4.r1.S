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

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha/beta into xmm2/xmm3 (persist across loop since xmm0/1 get used)
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3

    xorq    %r10, %r10          # i = 0

.Louter:
    xorpd   %xmm4, %xmm4        # tmp_i accumulator
    xorpd   %xmm5, %xmm5        # y_i accumulator

    movq    %r10, %rax
    imulq   %rdi, %rax          # i*n
    leaq    (%rsi,%rax,8), %r12 # A row pointer: &A[i*n]
    leaq    (%rdx,%rax,8), %r13 # B row pointer: &B[i*n]

    movq    %rdi, %r14          # n
    movq    %r14, %r15
    andq    $-4, %r15           # n rounded down to multiple of 4

    xorq    %r11, %r11          # j = 0
    cmpq    $4, %r14
    jb      .Lscalar_tail_setup

    vxorpd  %ymm6, %ymm6, %ymm6  # tmp_i vector accumulator
    vxorpd  %ymm7, %ymm7, %ymm7  # y_i vector accumulator

.Lvec_loop:
    cmpq    %r15, %r11
    jae     .Lvec_done

    vmovupd (%r12,%r11,8), %ymm8    # A[i*n+j .. +3]
    vmovupd (%r13,%r11,8), %ymm9    # B[i*n+j .. +3]
    vmovupd (%r8,%r11,8), %ymm10    # x[j .. +3]

    vmulpd  %ymm8, %ymm10, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6

    vmulpd  %ymm9, %ymm10, %ymm12
    vaddpd  %ymm12, %ymm7, %ymm7

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum ymm6 into xmm4, ymm7 into xmm5
    vextractf128 $1, %ymm6, %xmm13
    vextractf128 $1, %ymm7, %xmm14
    vaddpd  %xmm13, %xmm6, %xmm6
    vaddpd  %xmm14, %xmm7, %xmm7
    haddpd  %xmm6, %xmm6
    haddpd  %xmm7, %xmm7
    movsd   %xmm6, %xmm4
    movsd   %xmm7, %xmm5
    vzeroupper

.Lscalar_tail_setup:
.Lscalar_loop:
    cmpq    %r14, %r11
    jae     .Lscalar_done

    movsd   (%r12,%r11,8), %xmm8    # A[i*n+j]
    movsd   (%r8,%r11,8), %xmm9     # x[j]
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm4

    movsd   (%r13,%r11,8), %xmm10   # B[i*n+j]
    mulsd   %xmm9, %xmm10
    addsd   %xmm10, %xmm5

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    # store tmp[i] (not required but allowed)
    movsd   %xmm4, (%rcx,%r10,8)

    # y[i] = alpha*tmp_i + beta*y_i
    movsd   %xmm2, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret
