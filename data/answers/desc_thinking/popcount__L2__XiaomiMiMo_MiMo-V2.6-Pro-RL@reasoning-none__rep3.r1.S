        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rcx, %r13          # r13 = &counts[0]
        movq    %rsi, %r12          # r12 = &a[0]
        movq    %rdi, %rbx          # rbx = n

        # masks
        movabsq $0x5555555555555555, %rax
        vmovq   %rax, %xmm10
        vpunpcklqdq %xmm10, %xmm10, %xmm10   # xmm10 = [m1, m1]

        movabsq $0x3333333333333333, %rax
        vmovq   %rax, %xmm11
        vpunpcklqdq %xmm11, %xmm11, %xmm11   # xmm11 = [m2, m2]

        movabsq $0x0F0F0F0F0F0F0F0F, %rax
        vmovq   %rax, %xmm12
        vpunpcklqdq %xmm12, %xmm12, %xmm12   # xmm12 = [m4, m4]

        vpxor   %xmm13, %xmm13, %xmm13       # zero

        movq    %rbx, %rdi
        shrq    $2, %rdi                   # main loop count = n/4
        testq   %rdi, %rdi
        jz      .Ltail3

.Lloop4:
        vmovdqu 0(%r12),  %xmm0
        vmovdqu 16(%r12), %xmm1

        vmovdqa %xmm0, %xmm8
        vmovdqa %xmm1, %xmm9

        # popcount qwords in xmm8
        vpsrlq  $1, %xmm8, %xmm4
        vpand   %xmm10, %xmm4, %xmm4
        vpsubq  %xmm4, %xmm8, %xmm8
        vpsrlq  $2, %xmm8, %xmm5
        vpand   %xmm11, %xmm5, %xmm5
        vpand   %xmm11, %xmm8, %xmm8
        vpaddq  %xmm5, %xmm8, %xmm8
        vpsrlq  $4, %xmm8, %xmm6
        vpaddq  %xmm6, %xmm8, %xmm8
        vpand   %xmm12, %xmm8, %xmm8

        # popcount qwords in xmm9
        vpsrlq  $1, %xmm9, %xmm4
        vpand   %xmm10, %xmm4, %xmm4
        vpsubq  %xmm4, %xmm9, %xmm9
        vpsrlq  $2, %xmm9, %xmm5
        vpand   %xmm11, %xmm5, %xmm5
        vpand   %xmm11, %xmm9, %xmm9
        vpaddq  %xmm5, %xmm9, %xmm9
        vpsrlq  $4, %xmm9, %xmm6
        vpaddq  %xmm6, %xmm9, %xmm9
        vpand   %xmm12, %xmm9, %xmm9

        # sum bytes per qword
        vpsadbw %xmm13, %xmm8, %xmm8
        vpsadbw %xmm13, %xmm9, %xmm9

        # store results
        vmovq   %xmm8,  0(%r13)
        vpextrq $1, %xmm8,  8(%r13)
        vmovq   %xmm9, 16(%r13)
        vpextrq $1, %xmm9, 24(%r13)

        addq    $32, %r12
        addq    $32, %r13
        decq    %rdi
        jnz     .Lloop4

.Ltail3:
        movq    %rbx, %rdi
        andq    $3, %rdi
        jz      .Ldone

.Ltail_loop:
        movq    0(%r12), %rax
        call    .Lpop64
        movq    %rax, 0(%r13)
        addq    $8, %r12
        addq    $8, %r13
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

.Lpop64:
        movq    %rax, %rdx
        shrq    $1, %rdx
        movabsq $0x5555555555555555, %rcx
        andq    %rcx, %rdx
        subq    %rdx, %rax
        movq    %rax, %rdx
        shrq    $2, %rdx
        movabsq $0x3333333333333333, %rcx
        andq    %rcx, %rdx
        andq    %rcx, %rax
        addq    %rdx, %rax
        movq    %rax, %rdx
        shrq    $4, %rdx
        addq    %rdx, %rax
        movabsq $0x0F0F0F0F0F0F0F0F, %rcx
        andq    %rcx, %rax
        movq    %rax, %rdx
        shrq    $8, %rdx
        addq    %rdx, %rax
        movq    %rax, %rdx
        shrq    $16, %rdx
        addq    %rdx, %rax
        shrq    $32, %rax
        movzbl  %al, %eax
        ret
