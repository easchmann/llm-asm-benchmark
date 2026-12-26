        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        # rdi = n, rsi = current row of L, rdx = x, rcx = current y
        movq    %rdi, %r9              # rows remaining
        movl    $1, %r8d               # length of current row: i + 1

.Lrow_loop:
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator

        movq    %r8, %r10
        andq    $-4, %r10              # end of the four-element vector part
        xorl    %eax, %eax             # j = 0

        .p2align 4
.Lvector_loop:
        cmpq    %r10, %rax
        jae     .Lvector_done

        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        addq    $4, %rax
        jmp     .Lvector_loop

.Lvector_done:
        # Reduce the four vector lanes to one scalar in xmm0.
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        # Process the remaining zero to three elements.
        .p2align 4
.Lscalar_loop:
        cmpq    %r8, %rax
        jae     .Lstore

        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        incq    %rax
        jmp     .Lscalar_loop

.Lstore:
        vmovsd  %xmm0, (%rcx)

        addq    $8, %rcx               # next y element
        leaq    (%rsi,%rdi,8), %rsi     # next row of L
        incq    %r8                    # next row has one more element
        decq    %r9
        jnz     .Lrow_loop

        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
