        .text
        .globl scal
        .type scal, @function

scal:
        # rdi = n, xmm0 = a, rsi = x
        testq   %rdi, %rdi
        jle     .Ldone

        vbroadcastsd %xmm0, %ymm1      # broadcast a into all 4 lanes

        movq    %rdi, %rax             # rax = n
        shrq    $2, %rax               # rax = n / 4
        testq   %rax, %rax
        je      .Lrem_setup

.Lavx_loop:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        decq    %rax
        jne     .Lavx_loop

.Lrem_setup:
        andq    $3, %rdi               # rdi = n % 4
        testq   %rdi, %rdi
        je      .Ldone

.Lscalar_loop:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        decq    %rdi
        jne     .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size scal, .-scal
