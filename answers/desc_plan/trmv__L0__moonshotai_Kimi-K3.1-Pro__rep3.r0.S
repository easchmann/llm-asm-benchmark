        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        # r8 = matrix row stride in bytes (8 * n)
        leaq    0(,%rdi,8), %r8
        xorl    %eax, %eax              # i = 0

.Lrow_loop:
        leaq    1(%rax), %r9            # m = i + 1
        movq    %r9, %r11
        andq    $-4, %r11               # V = m rounded down to a multiple of 4

        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
        xorl    %r10d, %r10d            # j = 0

        testq   %r11, %r11
        je      .Lreduce

.Lvector_loop:
        vmovupd (%rsi,%r10,8), %ymm1
        vmulpd  (%rdx,%r10,8), %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lvector_loop

.Lreduce:
        # Sum the four accumulator lanes into the low double of xmm0.
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

        # Process the remaining zero to three elements.
        cmpq    %r9, %r10
        jae     .Lstore

.Lscalar_tail:
        vmovsd  (%rsi,%r10,8), %xmm1
        vmulsd  (%rdx,%r10,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        incq    %r10
        cmpq    %r9, %r10
        jb      .Lscalar_tail

.Lstore:
        vmovsd  %xmm0, (%rcx,%rax,8)     # y[i] = sum

        addq    %r8, %rsi                # advance to the next matrix row
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lrow_loop

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
