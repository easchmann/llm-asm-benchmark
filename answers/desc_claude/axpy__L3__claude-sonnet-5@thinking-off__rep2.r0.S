# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

.globl axpy
.type axpy,@function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast a into ymm1
    vbroadcastsd %xmm0, %ymm1

    movq    %rdi, %rcx
    xorq    %rax, %rax

    movq    %rcx, %r8
    andq    $~15, %r8          # r8 = n rounded down to multiple of 16

    testq   %r8, %r8
    jz      .Ltail_setup

.Lmain_loop:
    # process 16 doubles per iteration (4 ymm vectors)
    vmovupd   (%rsi,%rax,8), %ymm2
    vmovupd   32(%rsi,%rax,8), %ymm3
    vmovupd   64(%rsi,%rax,8), %ymm4
    vmovupd   96(%rsi,%rax,8), %ymm5

    vmovupd   (%rdx,%rax,8), %ymm6
    vmovupd   32(%rdx,%rax,8), %ymm7
    vmovupd   64(%rdx,%rax,8), %ymm8
    vmovupd   96(%rdx,%rax,8), %ymm9

    vfmadd231pd %ymm1, %ymm2, %ymm6
    vfmadd231pd %ymm1, %ymm3, %ymm7
    vfmadd231pd %ymm1, %ymm4, %ymm8
    vfmadd231pd %ymm1, %ymm5, %ymm9

    vmovupd   %ymm6, (%rdx,%rax,8)
    vmovupd   %ymm7, 32(%rdx,%rax,8)
    vmovupd   %ymm8, 64(%rdx,%rax,8)
    vmovupd   %ymm9, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %r8, %rax
    jb      .Lmain_loop

.Ltail_setup:
    # handle remaining elements, 4 at a time (AVX), then 1 at a time
    movq    %rcx, %r9
    subq    %rax, %r9          # remaining count
    cmpq    $4, %r9
    jb      .Lscalar_tail

    movq    %rcx, %r10
    subq    $3, %r10           # last index allowing +4 safe stride check via loop below

.Lvec4_loop:
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jb      .Lscalar_tail

    vmovupd   (%rsi,%rax,8), %ymm2
    vmovupd   (%rdx,%rax,8), %ymm6
    vfmadd231pd %ymm1, %ymm2, %ymm6
    vmovupd   %ymm6, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lvec4_loop

.Lscalar_tail:
    cmpq    %rcx, %rax
    jge     .Ldone

.Lscalar_loop:
    vmovsd    (%rsi,%rax,8), %xmm2
    vmovsd    (%rdx,%rax,8), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd    %xmm3, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
