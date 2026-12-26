        .text
        .globl axpy
        .type axpy, @function

axpy:
        # rdi = n, xmm0 = a, rsi = x, rdx = y
        vbroadcastsd %xmm0, %ymm1      # ymm1 = {a,a,a,a}
        xorq    %rcx, %rcx             # rcx = i = 0
        movq    %rdi, %r8
        andq    $-4, %r8               # r8 = n rounded down to multiple of 4

        testq   %r8, %r8
        je      .Lremainder

.Lloop4:
        vmovupd (%rsi,%rcx,8), %ymm2   # x[i..i+3]
        vmulpd  %ymm1, %ymm2, %ymm2    # a * x[i..i+3]
        vmovupd (%rdx,%rcx,8), %ymm3   # y[i..i+3]
        vaddpd  %ymm3, %ymm2, %ymm2    # a*x + y
        vmovupd %ymm2, (%rdx,%rcx,8)   # store
        addq    $4, %rcx
        cmpq    %r8, %rcx
        jl      .Lloop4

.Lremainder:
        cmpq    %rdi, %rcx
        jge     .Ldone

.Lloop1:
        movsd   (%rsi,%rcx,8), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   (%rdx,%rcx,8), %xmm2
        movsd   %xmm2, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop1

.Ldone:
        vzeroupper
        ret

        .size axpy, .-axpy
