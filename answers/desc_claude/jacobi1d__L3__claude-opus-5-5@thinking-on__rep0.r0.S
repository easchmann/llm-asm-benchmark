    .text
    .globl jacobi1d
    .type jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    vbroadcastsd .Lthree(%rip), %ymm15
    leaq    -1(%rsi), %r8            # r8 = n-1 (exclusive end of interior)

.Ltloop:
    # ---------- B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ----------
    movq    $1, %rax
.LBvec:
    leaq    4(%rax), %r9
    cmpq    %r8, %r9
    ja      .LBscalar
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    movq    %r9, %rax
    jmp     .LBvec
.LBscalar:
    cmpq    %r8, %rax
    jae     .LBdone
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .LBscalar
.LBdone:

    # ---------- A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ----------
    movq    $1, %rax
.LAvec:
    leaq    4(%rax), %r9
    cmpq    %r8, %r9
    ja      .LAscalar
    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    movq    %r9, %rax
    jmp     .LAvec
.LAscalar:
    cmpq    %r8, %rax
    jae     .LAdone
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .LAscalar
.LAdone:

    decq    %rdi
    jnz     .Ltloop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
