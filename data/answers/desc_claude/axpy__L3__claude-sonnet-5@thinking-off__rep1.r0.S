// void axpy(long n, double a, const double *x, double *y)
// System V AMD64 ABI:
//   rdi = n
//   xmm0 = a
//   rsi = x
//   rdx = y

.globl axpy
.type axpy,@function

axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    // Broadcast 'a' into ymm1 (4 copies) for AVX path
    vmovsd  %xmm0, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1

    movq    %rdi, %rcx          // rcx = n (remaining count)
    xorq    %rax, %rax          // rax = index

    movq    %rdi, %r8
    andq    $~3, %r8            // r8 = n rounded down to multiple of 4

.Lavx_loop:
    cmpq    %r8, %rax
    jge     .Lscalar_tail

    vmovupd (%rsi,%rax,8), %ymm2      // load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm3      // load y[i..i+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3   // ymm3 = ymm2*ymm1 + ymm3
    vmovupd %ymm3, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lavx_loop

.Lscalar_tail:
    cmpq    %rdi, %rax
    jge     .Ldone_vzero

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm3
    vfmadd231sd %xmm0, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Ldone_vzero:
    vzeroupper

.Ldone:
    ret

.size axpy, .-axpy
