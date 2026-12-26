    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    vbroadcastsd .LC3(%rip), %ymm15     # {3.0, 3.0, 3.0, 3.0}
    leaq    -1(%rsi), %r9               # r9 = n-1 (exclusive upper bound)

.Ltloop:
    # ---------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    movq    $1, %r8
.L1v:
    leaq    4(%r8), %rax
    cmpq    %r9, %rax
    jg      .L1s
    vmovupd -8(%rdx,%r8,8), %ymm0
    vaddpd  (%rdx,%r8,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)
    addq    $4, %r8
    jmp     .L1v
.L1s:
    cmpq    %r9, %r8
    jge     .L2start
    vmovsd  -8(%rdx,%r8,8), %xmm0
    vaddsd  (%rdx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .L1s

    # ---------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
.L2start:
    movq    $1, %r8
.L2v:
    leaq    4(%r8), %rax
    cmpq    %r9, %rax
    jg      .L2s
    vmovupd -8(%rcx,%r8,8), %ymm0
    vaddpd  (%rcx,%r8,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)
    addq    $4, %r8
    jmp     .L2v
.L2s:
    cmpq    %r9, %r8
    jge     .Ltnext
    vmovsd  -8(%rcx,%r8,8), %xmm0
    vaddsd  (%rcx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)
    incq    %r8
    jmp     .L2s

.Ltnext:
    decq    %rdi
    jnz     .Ltloop

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
