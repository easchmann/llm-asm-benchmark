    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    lea     -1(%rsi), %r8                 # r8 = n-1 (exclusive upper bound)
    vbroadcastsd .Lthree(%rip), %ymm15    # ymm15 = {3.0,3.0,3.0,3.0}

.Ltloop:
    # ---------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----------
    mov     $1, %rax
.L1v:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      .L1s
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    mov     %r9, %rax
    jmp     .L1v
.L1s:
    cmp     %r8, %rax
    jge     .L2
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .L1s

    # ---------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----------
.L2:
    mov     $1, %rax
.L2v:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      .L2s
    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    mov     %r9, %rax
    jmp     .L2v
.L2s:
    cmp     %r8, %rax
    jge     .Lnext
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    inc     %rax
    jmp     .L2s

.Lnext:
    dec     %rdi
    jnz     .Ltloop

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
