        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           # y cursor
        movq    (%rdx), %rax            # p = rowptr[0]

.Lrow:
        movq    8(%rdx), %rsi           # end = rowptr[i+1]
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0

.Lvector_loop:
        movq    %rsi, %r11
        subq    %rax, %r11              # remaining nonzeros
        cmpq    $4, %r11
        jl      .Lreduce

        vmovdqu (%rcx,%rax,8), %ymm3    # four 64-bit column indices
        vpcmpeqd %ymm4, %ymm4, %ymm4    # all gather lanes active
        vpxor   %ymm2, %ymm2, %ymm2
        vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm2

        vmovupd (%r8,%rax,8), %ymm1     # four matrix values
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        addq    $4, %rax
        jmp     .Lvector_loop

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_loop:
        cmpq    %rsi, %rax
        je      .Lstore

        movq    (%rcx,%rax,8), %r11     # column index
        vmovsd  (%r9,%r11,8), %xmm2
        vmulsd  (%r8,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        incq    %rax
        jmp     .Lscalar_loop

.Lstore:
        vmovsd  %xmm0, (%r10)
        addq    $8, %rdx
        addq    $8, %r10
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
