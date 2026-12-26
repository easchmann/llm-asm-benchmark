# void scal(long n, double a, double *x)
# n: %rdi, a: %xmm0, x: %rsi
# Multiplies x[0..n-1] by a in place. Uses AVX (no AVX-512).

        .text
        .globl  scal
        .type   scal, @function

scal:
        testq   %rdi, %rdi              # n <= 0: nothing to do
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}
        movq    %rdi, %rcx
        shrq    $3, %rcx                # rcx = n / 8 blocks
        jz      .Lrem4

.Lloop8:
        vmovupd (%rsi), %ymm1
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm1, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lloop8

.Lrem4:
        testq   $4, %rdi
        jz      .Lrem2
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        addq    $32, %rsi

.Lrem2:
        testq   $2, %rdi
        jz      .Lrem1
        vmovupd (%rsi), %xmm1
        vmulpd  %xmm0, %xmm1, %xmm1
        vmovupd %xmm1, (%rsi)
        addq    $16, %rsi

.Lrem1:
        testq   $1, %rdi
        jz      .Lexit_avx
        vmulsd  (%rsi), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi)

.Lexit_avx:
        vzeroupper                      # avoid AVX/SSE transition penalties

.Ldone:
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
