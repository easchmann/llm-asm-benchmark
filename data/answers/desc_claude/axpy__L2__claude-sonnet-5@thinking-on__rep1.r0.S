        .globl axpy
        .text
        .type axpy,@function
axpy:
        # rdi = n, xmm0 = a, rsi = x, rdx = y
        testq   %rdi, %rdi
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm0      # broadcast a into all 4 lanes

        movq    %rdi, %rcx
        shrq    $2, %rcx               # number of 4-wide (AVX) iterations
        xorq    %rax, %rax             # current index

.Lvec_loop:
        testq   %rcx, %rcx
        jz      .Lvec_done

        vmovupd (%rsi,%rax,8), %ymm1   # load x[i..i+3]
        vmovupd (%rdx,%rax,8), %ymm2   # load y[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1    # a*x
        vaddpd  %ymm2, %ymm1, %ymm1    # a*x + y
        vmovupd %ymm1, (%rdx,%rax,8)   # store result

        addq    $4, %rax
        decq    %rcx
        jmp     .Lvec_loop

.Lvec_done:
        vzeroupper                     # avoid AVX/SSE transition penalty

.Lscalar_tail:
        cmpq    %rdi, %rax
        jge     .Ldone

.Lscalar_loop:
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%rdx,%rax,8), %xmm1
        movsd   %xmm1, (%rdx,%rax,8)

        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lscalar_loop

.Ldone:
        ret
        .size axpy, .-axpy
