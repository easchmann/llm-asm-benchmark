        .text
        .globl axpy
        .type axpy,@function

# void axpy(long n, double a, const double *x, double *y)
# rdi = n, xmm0 = a, rsi = x, rdx = y

axpy:
        testq   %rdi, %rdi
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm0      # ymm0 = {a,a,a,a}, xmm0 low = a

        cmpq    $4, %rdi
        jl      .Lscalar_loop

.Lvec_loop:
        vmovupd (%rsi), %ymm1          # x[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1    # a*x
        vmovupd (%rdx), %ymm2          # y[i..i+3]
        vaddpd  %ymm1, %ymm2, %ymm1    # y + a*x
        vmovupd %ymm1, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

        cmpq    $4, %rdi
        jge     .Lvec_loop

        vzeroupper

        testq   %rdi, %rdi
        jle     .Ldone

.Lscalar_loop:
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rdx), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar_loop

.Ldone:
        ret

        .size axpy, .-axpy
