.section .text
.balign 32
.globl scal
.type scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone
    vbroadcastsd %xmm1, %ymm0
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Lvec_loop
.Lscalar_start:
    testq   %rcx, %rcx
    jz      .Lvec_loop
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_start
.Lvec_loop:
    subq    $4, %rdi
    jl      .Lscalar_end
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    jmp     .Lvec_loop
.Lscalar_end:
    addq    $4, %rdi
    jz      .Ldone
.Lscalar_loop:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop
.Ldone:
    vzeroupper
    ret
.size scal, .-scal
