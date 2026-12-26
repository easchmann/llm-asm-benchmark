# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

.globl axpy
.text

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # broadcast a into all 4 lanes of ymm0

    movq    %rdi, %rcx
    xorq    %rax, %rax             # index = 0

    # Process in chunks of 4 doubles with AVX
    movq    %rcx, %r8
    shrq    $2, %r8                # r8 = n / 4
    testq   %r8, %r8
    jz      .Ltail_setup

.Lmain_loop:
    vmovupd (%rsi,%rax,8), %ymm1       # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2       # load y[i..i+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2    # ymm2 = ymm1*ymm0 + ymm2
    vmovupd %ymm2, (%rdx,%rax,8)       # store y[i..i+3]
    addq    $4, %rax
    decq    %r8
    jnz     .Lmain_loop

.Ltail_setup:
    vzeroupper
    # remaining = n - rax
.Ltail_loop:
    cmpq    %rcx, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    ret
