    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    vbroadcastsd .Lthree(%rip), %ymm15
    leaq    -1(%rsi), %r8            # exclusive upper bound for i (n-1)

.Ltstep:
    # ---- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    movl    $1, %eax
.L1v:
    leaq    4(%rax), %r9
    cmpq    %r8, %r9
    ja      .L1s
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    movq    %r9, %rax
    jmp     .L1v
.L1s:
    cmpq    %r8, %rax
    jae     .L2start
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .L1s

    # ---- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
.L2start:
    movl    $1, %eax
.L2v:
    leaq    4(%rax), %r9
    cmpq    %r8, %r9
    ja      .L2s
    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    movq    %r9, %rax
    jmp     .L2v
.L2s:
    cmpq    %r8, %rax
    jae     .Lnext
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .L2s

.Lnext:
    decq    %rdi
    jnz     .Ltstep

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
