        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r12
        movq    24(%rsp), %rbx          # y

        xorl    %r12d, %r12d            # i = 0
        testq   %rdi, %rdi
        jle     .Ldone

.Lrow_loop:
        movq    (%rdx,%r12,8), %rsi     # k = rowptr[i]
        movq    8(%rdx,%r12,8), %r10    # end = rowptr[i+1]
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0

.Lvector_test:
        movq    %r10, %r11
        subq    %rsi, %r11              # end - k
        cmpq    $4, %r11
        jl      .Lreduce

        vmovdqu (%rcx,%rsi,8), %ymm1    # four 64-bit column indices
        vmovupd (%r8,%rsi,8), %ymm2     # four values

        vxorpd  %ymm3, %ymm3, %ymm3
        vpcmpeqd %ymm4, %ymm4, %ymm4    # fresh all-ones gather mask
        vgatherqpd (%r9,%ymm1,8), %ymm3, %ymm4

        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        addq    $4, %rsi
        jmp     .Lvector_test

.Lreduce:
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        cmpq    %r10, %rsi
        jge     .Lstore_row

.Lscalar_tail:
        movq    (%rcx,%rsi,8), %rax     # full 64-bit column index
        vmovsd  (%r8,%rsi,8), %xmm1
        vmovsd  (%r9,%rax,8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        incq    %rsi
        cmpq    %r10, %rsi
        jl      .Lscalar_tail

.Lstore_row:
        vmovsd  %xmm0, (%rbx,%r12,8)
        incq    %r12
        cmpq    %rdi, %r12
        jl      .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
