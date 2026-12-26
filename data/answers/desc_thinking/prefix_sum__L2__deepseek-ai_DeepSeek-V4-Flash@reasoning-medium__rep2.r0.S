        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        # rdi = n, rsi = a, rdx = out
        xorq    %rcx, %rcx            # i = 0
        xorq    %r8, %r8              # running = 0

        cmpq    $2, %rdi
        jl      .Lscalar_remainder    # if n < 2, handle scalar

        # vector loop processes 2 elements per iteration
        movq    %rdi, %r9
        subq    $2, %r9               # r9 = n - 2

.Lvector_loop:
        cmpq    %r9, %rcx
        jg      .Lscalar_remainder    # if i > n-2, exit vector loop

        # load a[i], a[i+1] into xmm0
        movdqu  (%rsi,%rcx,8), %xmm0

        # local inclusive scan of the two elements
        movdqa  %xmm0, %xmm1
        pslldq  $8, %xmm1             # [0, a[i]]
        paddq   %xmm1, %xmm0          # [a[i], a[i]+a[i+1]]

        # add running before updating it (old running)
        movq    %r8, %xmm2
        punpcklqdq %xmm2, %xmm2       # [running, running]
        paddq   %xmm2, %xmm0          # result = [running+a[i], running+a[i]+a[i+1]]
        movdqu  %xmm0, (%rdx,%rcx,8)  # store to out[i], out[i+1]

        # update running: running += a[i]+a[i+1]
        movdqa  %xmm0, %xmm3
        psrldq  $8, %xmm3             # [0, running+a[i]+a[i+1]]
        movq    %xmm3, %r10
        subq    %r8, %r10             # r10 = a[i]+a[i+1]
        addq    %r10, %r8             # running += ...

        addq    $2, %rcx
        jmp     .Lvector_loop

.Lscalar_remainder:
        # handle remaining 0 or 1 elements
        cmpq    %rdi, %rcx
        jge     .Ldone

.Lscalar_loop:
        movq    (%rsi,%rcx,8), %r10
        addq    %r10, %r8
        movq    %r8, (%rdx,%rcx,8)
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lscalar_loop

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum
