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
    vbroadcastsd .Lthree(%rip), %ymm15   # ymm15 = {3,3,3,3}; xmm15 low = 3.0
    lea     -1(%rsi), %r8                # r8 = n-1 (exclusive upper bound)

.Ltloop:
    # ---------- B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    mov     $1, %rax
.Lv1:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      .Ls1
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    mov     %r9, %rax
    jmp     .Lv1
.Ls1:
    cmp     %r8, %rax
    jge     .Ld1
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Ls1
.Ld1:

    # ---------- A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    mov     $1, %rax
.Lv2:
    lea     4(%rax), %r9
    cmp     %r8, %r9
    jg      .Ls2
    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    mov     %r9, %rax
    jmp     .Lv2
.Ls2:
    cmp     %r8, %rax
    jge     .Ld2
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    inc     %rax
    jmp     .Ls2
.Ld2:

    dec     %rdi
    jnz     .Ltloop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
