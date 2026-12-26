    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    vbroadcastsd .Lthree(%rip), %ymm15     # ymm15 = {3.0,3.0,3.0,3.0}
    leaq    -1(%rsi), %r10                 # r10 = n-1 (exclusive end)
    leaq    -4(%r10), %r11                 # r11 = n-5 (last start idx for 4-wide)

.Ltloop:
    # ---------- B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
    movq    $1, %rax
.Lv1:
    cmpq    %r11, %rax
    jg      .Ls1
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lv1
.Ls1:
    cmpq    %r10, %rax
    jge     .Ld1
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ls1
.Ld1:

    # ---------- A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
    movq    $1, %rax
.Lv2:
    cmpq    %r11, %rax
    jg      .Ls2
    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lv2
.Ls2:
    cmpq    %r10, %rax
    jge     .Ld2
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ls2
.Ld2:

    decq    %rdi
    jnz     .Ltloop

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
