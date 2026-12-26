    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # A-row accumulator
    vxorpd  %ymm3, %ymm3, %ymm3     # B-row accumulator
    xorl    %r11d, %r11d            # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lvector_done

    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]

    vmovupd (%rsi,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_loop

.Lvector_done:
    # Reduce the four lanes of each accumulator to its low scalar lane.
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

    vmovsd  (%r8,%r11,8), %xmm4

    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = A-row sum

    vmulsd  %xmm0, %xmm2, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm1, %xmm3, %xmm5     # beta * B-row sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)     # y[i]

    leaq    (%rsi,%rdi,8), %rsi     # Advance to the next A row
    leaq    (%rdx,%rdi,8), %rdx     # Advance to the next B row
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
