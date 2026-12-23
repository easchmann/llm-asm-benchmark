        .text
        .globl jacobi1d
        .type jacobi1d,@function
jacobi1d:
        # rdi = tsteps, rsi = n, rdx = A, rcx = B
        testq   %rdi, %rdi
        jle     .Lret

        movq    %rsi, %r9              # r9 = n

        vbroadcastsd .Lconst3(%rip), %ymm4   # ymm4 = {3.0,3.0,3.0,3.0}

.Louter:
        # ---------------------------------------------------------
        # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2
        # ---------------------------------------------------------
        movq    $1, %r11                # i = 1
        movq    %r9, %r8
        subq    $5, %r8                 # vector limit = n-5
.Lv1:
        cmpq    %r8, %r11
        jg      .Ls1setup
        vmovupd -8(%rdx,%r11,8), %ymm0  # A[i-1 .. i+2]
        vmovupd  (%rdx,%r11,8), %ymm1   # A[i   .. i+3]
        vmovupd  8(%rdx,%r11,8), %ymm2  # A[i+1 .. i+4]
        vaddpd  %ymm1, %ymm0, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vdivpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rcx,%r11,8)
        addq    $4, %r11
        jmp     .Lv1
.Ls1setup:
        movq    %r9, %r8
        subq    $2, %r8                 # scalar limit = n-2
.Ls1:
        cmpq    %r8, %r11
        jg      .Lphase2
        movsd   -8(%rdx,%r11,8), %xmm0
        addsd    (%rdx,%r11,8), %xmm0
        addsd    8(%rdx,%r11,8), %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, (%rcx,%r11,8)
        incq    %r11
        jmp     .Ls1

.Lphase2:
        # ---------------------------------------------------------
        # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2
        # ---------------------------------------------------------
        movq    $1, %r11
        movq    %r9, %r8
        subq    $5, %r8
.Lv2:
        cmpq    %r8, %r11
        jg      .Ls2setup
        vmovupd -8(%rcx,%r11,8), %ymm0
        vmovupd  (%rcx,%r11,8), %ymm1
        vmovupd  8(%rcx,%r11,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm3
        vaddpd  %ymm2, %ymm3, %ymm3
        vdivpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx,%r11,8)
        addq    $4, %r11
        jmp     .Lv2
.Ls2setup:
        movq    %r9, %r8
        subq    $2, %r8
.Ls2:
        cmpq    %r8, %r11
        jg      .Lnext
        movsd   -8(%rcx,%r11,8), %xmm0
        addsd    (%rcx,%r11,8), %xmm0
        addsd    8(%rcx,%r11,8), %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, (%rdx,%r11,8)
        incq    %r11
        jmp     .Ls2

.Lnext:
        decq    %rdi
        jnz     .Louter

        vzeroupper
.Lret:
        ret
        .size jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.Lconst3:
        .double 3.0
