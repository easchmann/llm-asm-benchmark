# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y
.globl axpy
.type axpy,@function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # broadcast a into ymm1

    movq    %rdi, %rcx
    shrq    $2, %rcx               # number of groups of 4
    movq    %rdi, %r8
    andq    $3, %r8                # remainder count

    xorq    %rax, %rax             # index

.Lavx_loop:
    testq   %rcx, %rcx
    jz      .Lscalar_prep

    vmovupd (%rsi,%rax,8), %ymm2       # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3       # load y[i..i+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3    # ymm3 = ymm2*ymm1 + ymm3
    vmovupd %ymm3, (%rdx,%rax,8)

    addq    $4, %rax
    decq    %rcx
    jmp     .Lavx_loop

.Lscalar_prep:
    testq   %r8, %r8
    jz      .Ldone_vzero

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vfmadd231sd %xmm0, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdx,%rax,8)

    incq    %rax
    decq    %r8
    jnz     .Lscalar_loop

.Ldone_vzero:
    vzeroupper
.Ldone:
    ret

.size axpy,.-axpy
