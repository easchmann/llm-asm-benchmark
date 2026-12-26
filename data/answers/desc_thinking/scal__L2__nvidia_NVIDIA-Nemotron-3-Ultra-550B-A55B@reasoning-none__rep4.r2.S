.section .text
.balign 32
.globl scal
.type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone
    vbroadcastsd %xmm1, %ymm0
    movq    %rdi, %rcx
    shrq    $2, %rcx        # rcx = n / 4 (number of 4-element vectors)
    andq    $3, %rdi        # rdi = n % 4 (remaining elements)
    testq   %rcx, %rcx
    jz      .Lscalar_loop
.Lvec_loop:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lvec_loop
.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop
.Ldone:
    vzeroupper
    ret
.size scal, .-scal
