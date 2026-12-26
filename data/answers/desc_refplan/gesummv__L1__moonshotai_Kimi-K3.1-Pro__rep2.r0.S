.text
.globl gesummv
.type gesummv, @function
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to a multiple of 4
    xorl    %r10d, %r10d           # i = 0

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2    # A-row sum
    vxorpd  %ymm3, %ymm3, %ymm3    # B-row sum
    xorl    %r11d, %r11d           # j = 0

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lreduce

    vmovupd (%r8,%r11,8), %ymm4
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    jmp     .Lvector_loop

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    movq    %rax, %r11             # first column not handled by vectors

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lrow_finish

    vmovsd  (%r8,%r11,8), %xmm4
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    jmp     .Lscalar_loop

.Lrow_finish:
    vmovsd  %xmm2, (%rcx,%r10,8)   # tmp[i] = A-row sum

    vmulsd  %xmm2, %xmm0, %xmm4    # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5    # beta * B-row sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)

    leaq    (%rsi,%rdi,8), %rsi    # advance A by one row
    leaq    (%rdx,%rdi,8), %rdx    # advance B by one row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    vzeroupper
    ret
.size gesummv, .-gesummv

.section .note.GNU-stack,"",@progbits
