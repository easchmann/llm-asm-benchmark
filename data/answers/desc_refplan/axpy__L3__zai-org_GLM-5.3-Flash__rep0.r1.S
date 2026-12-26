# void axpy(long n, double a, const double *x, double *y)
# y[i] += a * x[i] for i = 0..n-1
# GNU assembler, AT&T syntax, System V AMD64

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # %rdi = n
    # %xmm0 = a
    # %rsi = x
    # %rdx = y

    # %rax = n & -4  (end index for the vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = broadcast a to all 4 lanes (low lane still holds a)
    vbroadcastsd    %xmm0, %ymm0

    # ---- vector loop: 4 doubles per iteration ----
    # i in %rcx, while i < %rax
    xorq    %rcx, %rcx
.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lscalar_start

    vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lscalar_start:
    # clear the upper halves before the scalar xmm code
    vzeroupper

    # ---- scalar loop: handle the last n & 3 elements ----
    # i in %rax, while i < n (%rdi)
    movq    %rcx, %rax
.Lscalar_loop:
    cmpq    %rdi, %rax
    jae     .Ldone

    vmulsd  (%rsi,%rax,8), %xmm0, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)

    addq    $1, %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   axpy, .-axpy
