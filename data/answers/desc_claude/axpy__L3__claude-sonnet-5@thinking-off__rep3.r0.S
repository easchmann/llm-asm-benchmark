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

    # broadcast a into ymm1 for AVX path
    vbroadcastsd %xmm0, %ymm1

    movq    %rdi, %rcx
    xorq    %rax, %rax

    # process 4 doubles at a time with AVX
    movq    %rcx, %r8
    shrq    $2, %r8
    testq   %r8, %r8
    je      .Ltail_setup

.Lavx_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    decq    %r8
    jnz     .Lavx_loop

.Ltail_setup:
    vzeroupper

.Ltail_loop:
    cmpq    %rcx, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   %xmm0, %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%rax,8)
    incq    %rax
    jmp     .Ltail_loop

.Ldone:
    ret
