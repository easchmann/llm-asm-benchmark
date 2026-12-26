.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    movq    %r12, %r15
    andq    $-4, %r15

    vbroadcastsd %xmm0, %ymm0

    xorl    %r9d, %r9d

.Li_loop:
    cmpq    %r9, %rbx
    jge     .Li_done

    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %r8

    leaq    (%r9, $1), %r11

.Lk_loop:
    cmpq    %r11, %rbx
    jge     .Lk_done

    movq    %r11, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    leaq    (%r13, %rax, 8), %rax

    vmovsd  (%rax), %ymm2

    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %rax

    movq    %r8, %rcx
    movq    %rax, %rdx

    xorl    %r10d, %r10d

.Lk_vec:
    cmpq    %r10, %r15
    jge     .Lk_vec_done

    imulq   $8, %r10, %rsi
    vmovupd (%rcx, %rsi), %ymm3
    vmovupd (%rdx, %rsi), %ymm4
    vmulps  %ymm2, %ymm4, %ymm4
    vaddps  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rcx, %rsi)

    addq    $4, %r10
    jmp     .Lk_vec

.Lk_vec_done:

    movq    %r15, %r10
.Lk_scalar:
    cmpq    %r10, %r12
    jge     .Lk_scalar_done

    imulq   $8, %r10, %rsi
    leaq    (%rcx, %rsi), %rax
    leaq    (%rdx, %rsi), %rdi  # Using rdi temporarily, it's caller-saved
    vmovsd  (%rax), %xmm3
    vmulsd  (%rdi), %xmm2, %xmm3
    vaddsd  %xmm3, (%rax), %xmm3
    movsd   %xmm3, (%rax)

    addq    $1, %r10
    jmp     .Lk_scalar

.Lk_scalar_done:

    addq    $1, %r11
    jmp     .Lk_loop

.Lk_done:

    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %r8

    xorl    %r10d, %r10d
.Lscale_vec:
    cmpq    %r10, %r15
    jge     .Lscale_vec_done

    imulq   $8, %r10, %rsi
    vmovupd (%r8, %rsi), %ymm3
    vmulps  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rsi)

    addq    $4, %r10
    jmp     .Lscale_vec

.Lscale_vec_done:

    movq    %r15, %r10
.Lscale_scalar:
    cmpq    %r10, %r12
    jge     .Lscale_scalar_done

    imulq   $8, %r10, %rsi
    leaq    (%r8, %rsi), %rax
    vmulsd  (%rax), %xmm3
    vmulsd  %xmm3, %xmm0, %xmm3
    movsd   %xmm3, (%rax)

    addq    $1, %r10
    jmp     .Lscale_scalar

.Lscale_scalar_done:

    addq    $1, %r9
    jmp     .Li_loop

.Li_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
