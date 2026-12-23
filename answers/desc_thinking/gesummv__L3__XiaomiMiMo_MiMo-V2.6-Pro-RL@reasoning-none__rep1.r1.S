        .text
        .globl gesummv
        .type gesummv, @function
gesummv:
        # Arguments:
        #   rdi = n, xmm0 = alpha, xmm1 = beta
        #   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

        # Save callee-saved registers we use
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        testq   %rdi, %rdi
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha
        vbroadcastsd %xmm1, %ymm1   # ymm1 = beta

        movq    %rdi, %r10          # Row counter

.Lrow:
        vpxor   %ymm2, %ymm2, %ymm2 # accA = 0
        vpxor   %ymm3, %ymm3, %ymm3 # accB = 0

        # n = rdi
        movq    %rdi, %r11          # Column counter
        movq    %rsi, %rax          # pA
        movq    %rdx, %rbx          # pB
        movq    %r8,  %r12          # pX

.Lchunk:
        cmpq    $4, %r11
        jl      .Ltail

        vmovupd (%rax), %ymm4       # A row segment
        vmovupd (%r12), %ymm5       # x segment
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd (%rbx), %ymm6       # B row segment
        vmulpd  %ymm5, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $32, %rax
        addq    $32, %rbx
        addq    $32, %r12
        subq    $4,   %r11
        jmp     .Lchunk

.Ltail:
        testq   %r11, %r11
        jz      .Lreduce

.Lscalar:
        vmovsd  (%rax), %xmm4
        vmovsd  (%r12), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2

        vmovsd  (%rbx), %xmm4
        vmulsd  %xmm5, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3

        addq    $8, %rax
        addq    $8, %rbx
        addq    $8, %r12
        decq    %r11
        jnz     .Lscalar

.Lreduce:
        # Reduce accA (ymm2)
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        # Reduce accB (ymm3)
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        # tmp[i] = accA (A*x) -- optional; store to tmp
        vmovsd  %xmm2, (%rcx)

        # y[i] = alpha*accA + beta*accB
        vmulsd  %xmm2, %xmm0, %xmm2   # xmm0 low = alpha
        vmulsd  %xmm3, %xmm1, %xmm3   # xmm1 low = beta
        vaddsd  %xmm2, %xmm3, %xmm2
        vmovsd  %xmm2, (%r9)

        # Advance pointers for next row
        # A and B need += n*8
        movq    %rdi, %r13
        salq    $3, %r13             # r13 = n*8

        addq    %r13, %rsi
        addq    %r13, %rdx
        addq    $8, %rcx
        addq    $8, %r9

        decq    %r10
        jnz     .Lrow

.Ldone:
        vzeroupper

        # Restore callee-saved registers
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
