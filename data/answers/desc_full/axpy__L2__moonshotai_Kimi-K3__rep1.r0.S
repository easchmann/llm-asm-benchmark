/*
 * axpy: y = a*x + y
 *
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI argument registers:
 *   %rdi  = n
 *   %xmm0 = a
 *   %rsi  = x
 *   %rdx  = y
 *
 * Uses 256-bit AVX.  Main loop is unrolled 4x (16 doubles per
 * iteration), followed by 4-wide and scalar remainder loops.
 */

    .text
    .globl axpy
    .type axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm0        # ymm0 = (a, a, a, a)

    cmpq $16, %rdi
    jb .Lsmall

    movq %rdi, %rcx
    andq $-16, %rcx                  # rcx = n rounded down to a multiple of 16
    xorl %eax, %eax                  # rax = i

    .p2align 4
.Lmain_loop:
    vmovupd   (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 64(%rsi,%rax,8), %ymm3
    vmovupd 96(%rsi,%rax,8), %ymm4

    vmulpd %ymm0, %ymm1, %ymm1       # a * x[i .. i+15]
    vmulpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm0, %ymm4, %ymm4

    vaddpd   (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd 32(%rdx,%rax,8), %ymm2, %ymm2
    vaddpd 64(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd 96(%rdx,%rax,8), %ymm4, %ymm4

    vmovupd %ymm1,   (%rdx,%rax,8)
    vmovupd %ymm2, 32(%rdx,%rax,8)
    vmovupd %ymm3, 64(%rdx,%rax,8)
    vmovupd %ymm4, 96(%rdx,%rax,8)

    addq $16, %rax
    cmpq %rax, %rcx
    jne .Lmain_loop

    cmpq %rcx, %rdi
    je .Ldone                        # n was a multiple of 16

.Lrem4:                              # 4 doubles per iteration
    movq %rdi, %rcx
    andq $-4, %rcx                   # rcx = n rounded down to a multiple of 4
    cmpq %rax, %rcx
    je .Lrem1

    .p2align 4
.Lrem4_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vaddpd (%rdx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)

    addq $4, %rax
    cmpq %rax, %rcx
    jne .Lrem4_loop

.Lrem1:                              # 0..3 leftover doubles
    cmpq %rax, %rdi
    je .Ldone

.Lrem1_loop:
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx,%rax,8)

    addq $1, %rax
    cmpq %rax, %rdi
    jne .Lrem1_loop

.Ldone:
    vzeroupper
    ret

.Lsmall:                             # n < 16
    xorl %eax, %eax
    jmp .Lrem4

    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
