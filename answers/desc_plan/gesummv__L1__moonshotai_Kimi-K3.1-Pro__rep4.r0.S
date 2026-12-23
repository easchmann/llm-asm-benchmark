    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve the arguments needed throughout the computation.
    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = current row of A
    movq    %rdx, %r14              # r14 = current row of B
    movq    %r8,  %r15              # r15 = x
    vmovapd %xmm0, %xmm14           # xmm14 = alpha
    vmovapd %xmm1, %xmm15           # xmm15 = beta

    movq    %r12, %rbx
    shlq    $3, %rbx                # rbx = row stride in bytes

    movq    %r12, %rdi
    andq    $-4, %rdi               # rdi = n rounded down to a multiple of 4

    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # A dot-product accumulator
    vxorpd  %ymm1, %ymm1, %ymm1     # B dot-product accumulator
    xorl    %r11d, %r11d            # j = 0

.Lvector_test:
    cmpq    %rdi, %r11
    jge     .Lreduce

    vmovupd (%r15,%r11,8), %ymm2    # x[j..j+3]

    vmovupd (%r13,%r11,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd (%r14,%r11,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $4, %r11
    jmp     .Lvector_test

.Lreduce:
    # Reduce the four A lanes to the scalar sum in xmm4.
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    # Reduce the four B lanes to the scalar sum in xmm5.
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    movq    %rdi, %r11              # j = n4

.Ltail_test:
    cmpq    %r12, %r11
    jge     .Lrow_outputs

    vmovsd  (%r15,%r11,8), %xmm6    # x[j]

    vmovsd  (%r13,%r11,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4

    vmovsd  (%r14,%r11,8), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm5, %xmm5

    incq    %r11
    jmp     .Ltail_test

.Lrow_outputs:
    vmovsd  %xmm4, (%rcx,%r10,8)    # tmp[i] = unscaled A sum

    vmulsd  %xmm14, %xmm4, %xmm4    # alpha * tmp[i]
    vmulsd  %xmm15, %xmm5, %xmm5    # beta * B sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     # y[i]

    addq    %rbx, %r13
    addq    %rbx, %r14
    incq    %r10
    cmpq    %r12, %r10
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
