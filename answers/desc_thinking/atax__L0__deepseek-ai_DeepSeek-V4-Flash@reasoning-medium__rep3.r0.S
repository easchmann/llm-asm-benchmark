        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15

        movq    %rdi, %r12              # m
        movq    %rsi, %r13              # n

        # zero y[0..n-1]
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %r11, %r11
.Lzero_y:
        cmpq    %r13, %r11
        jge     .Lzero_y_end
        movq    %r13, %rax
        subq    %r11, %rax
        cmpq    $4, %rax
        jl      .Lzero_y_scalar
        vmovupd %ymm0, (%r8,%r11,8)
        addq    $4, %r11
        jmp     .Lzero_y
.Lzero_y_scalar:
        vmovsd  %xmm0, (%r8,%r11,8)
        incq    %r11
        jmp     .Lzero_y
.Lzero_y_end:

        # main i loop
        xorq    %rbx, %rbx
.Li_loop:
        cmpq    %r12, %rbx
        jge     .Li_loop_end

        # r15 = A + i*n*8
        movq    %rbx, %rax
        imulq   %r13, %rax
        shlq    $3, %rax
        leaq    (%rdx,%rax), %r15

        # compute tmp[i] = dot(A[i,:], x)
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %r11, %r11
.Ltmp_loop:
        cmpq    %r13, %r11
        jge     .Ltmp_loop_end
        movq    %r13, %rax
        subq    %r11, %rax
        cmpq    $4, %rax
        jl      .Ltmp_scalar
        vmovupd (%r15,%r11,8), %ymm2
        vmovupd (%rcx,%r11,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $4, %r11
        jmp     .Ltmp_loop
.Ltmp_scalar:
        vmovsd  (%r15,%r11,8), %xmm2
        vmovsd  (%rcx,%r11,8), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r11
        jmp     .Ltmp_loop
.Ltmp_loop_end:

        # horizontal sum of ymm1 -> xmm0
        vmovapd %ymm1, %ymm2
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm0

        # tmp[i] = xmm0
        vmovsd  %xmm0, (%r9,%rbx,8)

        # broadcast tmp[i] for later use
        vbroadcastsd %xmm0, %ymm0

        # update y[j] += A[i*n+j] * tmp[i]
        xorq    %r11, %r11
.Ly_loop:
        cmpq    %r13, %r11
        jge     .Ly_loop_end
        movq    %r13, %rax
        subq    %r11, %rax
        cmpq    $4, %rax
        jl      .Ly_scalar
        vmovupd (%r8,%r11,8), %ymm1
        vmovupd (%r15,%r11,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%r11,8)
        addq    $4, %r11
        jmp     .Ly_loop
.Ly_scalar:
        vmovsd  (%r8,%r11,8), %xmm1
        vmovsd  (%r15,%r11,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r11,8)
        incq    %r11
        jmp     .Ly_loop
.Ly_loop_end:

        incq    %rbx
        jmp     .Li_loop
.Li_loop_end:

        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
.size   atax, .-atax
