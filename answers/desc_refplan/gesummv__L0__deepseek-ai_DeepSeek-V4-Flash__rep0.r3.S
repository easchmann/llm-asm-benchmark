    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    pushq   %rbx                # save callee-saved registers we use
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r10          # r10 = n (original)
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n & -4

    movq    %rdi, %r11
    shlq    $3, %r11            # r11 = 8 * n

    xorq    %r12, %r12          # i = 0

.Lrow_loop:
    cmpq    %r10, %r12
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # A-sum
    vxorpd  %ymm3, %ymm3, %ymm3     # B-sum

    xorq    %r13, %r13          # j = 0
    cmpq    %rax, %r13
    jge     .Lscalar_loop

.Lvector_loop:
    vmovupd (%r8,%r13,8), %ymm4       # x[j..j+3]
    vmovupd (%rsi,%r13,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5       # A*x
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r13,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5       # B*x
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r13
    cmpq    %rax, %r13
    jl      .Lvector_loop

.Lscalar_loop:
    cmpq    %r10, %r13
    jge     .Lreduce

    movsd   (%r8,%r13,8), %xmm4
    movsd   (%rsi,%r13,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2
    movsd   (%rdx,%r13,8), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm3

    incq    %r13
    jmp     .Lscalar_loop

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vmovddup %xmm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovddup %xmm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    movsd   %xmm2, (%rcx,%r12,8)     # tmp[i]

    vmovsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4      # alpha * A
    vmovsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5      # beta * B
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%r9,%r12,8)     # y[i]

    addq    %r11, %rsi
    addq    %r11, %rdx

    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gesummv, .-gesummv
