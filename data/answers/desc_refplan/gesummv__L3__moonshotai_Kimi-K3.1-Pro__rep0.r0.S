    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi = n, rsi = current A row, rdx = current B row
    # rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to a multiple of 4
    xorl    %r10d, %r10d           # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2    # partial sums for A
    vxorpd  %ymm3, %ymm3, %ymm3    # partial sums for B
    xorl    %r11d, %r11d           # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lreduce

    vmovupd (%r8,%r11,8), %ymm4    # x[j..j+3]

    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    # Reduce the four A lanes to the low double of xmm2.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    # Reduce the four B lanes to the low double of xmm3.
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore

    vmovsd  (%r8,%r11,8), %xmm4    # x[j]

    vmovsd  (%rsi,%r11,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)   # tmp[i] = unscaled A-row sum

    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * A sum
    vmulsd  %xmm1, %xmm3, %xmm3    # beta  * B sum
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    leaq    (%rsi,%rdi,8), %rsi    # advance to the next A row
    leaq    (%rdx,%rdi,8), %rdx    # advance to the next B row
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
