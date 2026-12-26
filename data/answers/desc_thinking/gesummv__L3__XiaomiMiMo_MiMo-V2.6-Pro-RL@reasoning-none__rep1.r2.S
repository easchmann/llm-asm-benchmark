        .text
        .globl gesummv
        .type gesummv, @function
gesummv:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone

        # Duplicate scalar alpha and beta into low "d" registers for later use
        # xmm8 = alpha scalar, xmm9 = beta scalar (already in xmm0/xmm1)
        vmovaps %xmm0, %xmm8    # save alpha scalar
        vmovaps %xmm1, %xmm9    # save beta  scalar

        vbroadcastsd %xmm0, %ymm8   # alpha vector
        vbroadcastsd %xmm1, %ymm9   # beta  vector

        movq    %rdi, %r15              # row counter = n

.Lrow:
        vpxor   %ymm2, %ymm2, %ymm2    # accA = 0
        vpxor   %ymm3, %ymm3, %ymm3    # accB = 0

        movq    %rdi, %r11              # col counter = n
        movq    %rsi, %rax              # pA
        movq    %rdx, %rbx              # pB
        movq    %r8,  %r12              # pX

.Lvec:
        cmpq    $4, %r11
        jl      .Lrest

        vmovupd (%rax),  %ymm4
        vmovupd (%r12),  %ymm5
        vmovupd (%rbx),  %ymm6

        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmulpd  %ymm5, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $32, %rax
        addq    $32, %rbx
        addq    $32, %r12
        subq    $4,   %r11
        jmp     .Lvec

.Lrest:
        testq   %r11, %r11
        jz      .Lred

.Lsc:
        vmovsd  (%rax), %xmm4
        vmovsd  (%r12), %xmm5
        vmovsd  (%rbx), %xmm6

        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3

        addq    $8, %rax
        addq    $8, %rbx
        addq    $8, %r12
        decq    %r11
        jnz     .Lsc

.Lred:
        # Reduce ymm2 -> low scalar in xmm2
        vextractf128 $1, %ymm2, %xmm10
        vaddpd  %xmm10, %xmm2, %xmm2    # 2 Adds in xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     # scalar total in low lane

        # Reduce ymm3 -> low scalar in xmm3
        vextractf128 $1, %ymm3, %xmm11
        vaddpd  %xmm11, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3

        vmovsd  %xmm2, (%rcx)           # tmp[i] = accA

        vmulsd  %xmm8, %xmm2, %xmm2     # alpha * accA
        vmulsd  %xmm9, %xmm3, %xmm3     # beta  * accB
        vaddsd  %xmm2, %xmm3, %xmm2     # sum
        vmovsd  %xmm2, (%r9)            # y[i] = sum

        # Advance A, B by n*8, tmp, y by 8
        movq    %rdi, %r13
        shlq    $3, %r13
        addq    %r13, %rsi
        addq    %r13, %rdx
        addq    $8, %rcx
        addq    $8, %r9

        decq    %r15
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
