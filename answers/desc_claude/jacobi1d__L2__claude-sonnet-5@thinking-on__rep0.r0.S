    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .align 16
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push    %r12
    push    %r13

    movq    %rdi, %r8          # r8 = tsteps
    movq    %rsi, %r9          # r9 = n
    leaq    -2(%r9), %r12      # r12 = m = n - 2  (number of interior points)

    vbroadcastsd .Lthree(%rip), %ymm0   # ymm0 = {3.0,3.0,3.0,3.0}

    testq   %r12, %r12
    jle     .Ldone

.Louter:
    testq   %r8, %r8
    jle     .Ldone

    # ---------- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  src=A(rdx), dst=B(rcx) ----------
    movq    $1, %r11
    movq    %r12, %r13

.Lp1_vec:
    cmpq    $4, %r13
    jl      .Lp1_scalar

    vmovupd -8(%rdx,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmovupd 8(%rdx,%r11,8), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vdivpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)

    addq    $4, %r11
    subq    $4, %r13
    jmp     .Lp1_vec

.Lp1_scalar:
    testq   %r13, %r13
    jle     .Lp1_done

    movsd   -8(%rdx,%r11,8), %xmm1
    movsd   (%rdx,%r11,8), %xmm2
    movsd   8(%rdx,%r11,8), %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%r11,8)

    incq    %r11
    decq    %r13
    jmp     .Lp1_scalar

.Lp1_done:

    # ---------- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  src=B(rcx), dst=A(rdx) ----------
    movq    $1, %r11
    movq    %r12, %r13

.Lp2_vec:
    cmpq    $4, %r13
    jl      .Lp2_scalar

    vmovupd -8(%rcx,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmovupd 8(%rcx,%r11,8), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vdivpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)

    addq    $4, %r11
    subq    $4, %r13
    jmp     .Lp2_vec

.Lp2_scalar:
    testq   %r13, %r13
    jle     .Lp2_done

    movsd   -8(%rcx,%r11,8), %xmm1
    movsd   (%rcx,%r11,8), %xmm2
    movsd   8(%rcx,%r11,8), %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%r11,8)

    incq    %r11
    decq    %r13
    jmp     .Lp2_scalar

.Lp2_done:

    decq    %r8
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    ret

    .size jacobi1d, . - jacobi1d
