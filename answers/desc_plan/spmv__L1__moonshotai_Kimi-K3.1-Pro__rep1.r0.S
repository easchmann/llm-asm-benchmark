        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        # Load the seventh argument, y, without modifying the stack.
        movq    8(%rsp), %r10

.Lrow_loop:
        # RAX = k = rowptr[i], R11 = end = rowptr[i+1].
        movq    0(%rdx), %rax
        movq    8(%rdx), %r11

        # RSI = number of nonzeros remaining in this row.
        movq    %r11, %rsi
        subq    %rax, %rsi

        # Four vector partial sums and one scalar tail sum.
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm1, %xmm1, %xmm1

        cmpq    $4, %rsi
        jb      .Ltail_test

.Lvector_loop:
        # Load val[k..k+3] and the four 64-bit column indices.
        vmovupd (%r8,%rax,8), %ymm2
        vmovdqu (%rcx,%rax,8), %ymm3

        # Gather x[col[k..k+3]].  The gather consumes its mask, so
        # recreate an all-active mask on every iteration.
        vpcmpeqq %ymm5, %ymm5, %ymm5
        vgatherqpd (%r9,%ymm3,8), %ymm5, %ymm4

        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        addq    $4, %rax
        subq    $4, %rsi
        cmpq    $4, %rsi
        jae     .Lvector_loop

.Ltail_test:
        cmpq    %r11, %rax
        jge     .Lreduce

.Ltail_loop:
        vmovsd  (%r8,%rax,8), %xmm2
        movq    (%rcx,%rax,8), %rsi
        vmulsd  (%r9,%rsi,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        addq    $1, %rax
        cmpq    %r11, %rax
        jl      .Ltail_loop

.Lreduce:
        # Add the upper two vector lanes to the lower two.
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0

        # Add the remaining two lanes, then include the scalar tail.
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0

        vmovsd  %xmm0, 0(%r10)

        addq    $8, %rdx
        addq    $8, %r10
        decq    %rdi
        jnz     .Lrow_loop

        vzeroupper
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
