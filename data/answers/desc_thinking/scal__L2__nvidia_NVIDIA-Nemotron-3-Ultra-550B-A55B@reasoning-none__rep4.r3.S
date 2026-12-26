.section .text
.balign 32
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm1 = a (double)
    # rsi = x (double *)
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm1, %ymm0     # ymm0 = [a,a,a,a]

    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4 (number of 4-element vectors)
    testq   %rcx, %rcx
    jz      .Lscalar_loop

.Lvec_loop:
    vmovapd %ymm0, (%rsi)         # store 4 doubles
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvec_loop

.Lscalar_loop:
    andq    $3, %rdi              # rdi = n % 4 (remaining elements)
    testq   %rdi, %rdi
    jz      .Ldone
    vmovsd  %xmm0, (%rsi)         # store 1 double (low 64 bits of xmm0 = a)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
