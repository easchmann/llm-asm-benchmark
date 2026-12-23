.section .text
.globl jacobi1d
.type jacobi1d, @function

.macro DO_PASS src dst
    leaq 8(\src), %rax
    leaq 8(\dst), %rcx
    movq %r10, %rdx
    testq %rdx, %rdx
    jz .Lscalar_\@
    .p2align 4
.Lvec_loop_\@:
        vmovupd -8(%rax), %ymm0
        vmovupd (%rax), %ymm1
        vmovupd 8(%rax), %ymm2
        vaddpd %ymm1, %ymm0, %ymm0
        vaddpd %ymm2, %ymm0, %ymm0
        vmulpd %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq $32, %rax
        addq $32, %rcx
        decq %rdx
        jnz .Lvec_loop_\@
.Lscalar_\@:
    movq %r11, %rdx
    testq %rdx, %rdx
    jz .Lpass_done_\@
    .p2align 4
.Lscalar_loop_\@:
        vmovsd -8(%rax), %xmm0
        vaddsd (%rax), %xmm0, %xmm0
        vaddsd 8(%rax), %xmm0, %xmm0
        vmulsd %xmm5, %xmm0, %xmm0
        vmovsd %xmm0, (%rcx)
        addq $8, %rax
        addq $8, %rcx
        decq %rdx
        jnz .Lscalar_loop_\@
.Lpass_done_\@:
.endm

jacobi1d:
    pushq %r12
    pushq %r13
    movq %rdx, %r12
    movq %rcx, %r13

    vbroadcastsd one_third(%rip), %ymm5

    movq %rsi, %rax
    subq $2, %rax
    movq %rax, %r10
    shrq $2, %r10
    andq $3, %rax
    movq %rax, %r11

    testq %rdi, %rdi
    jz .Lend
.Louter_loop:
    DO_PASS %r12, %r13
    DO_PASS %r13, %r12
    decq %rdi
    jnz .Louter_loop

.Lend:
    popq %r13
    popq %r12
    ret

.section .rodata
.align 8
one_third:
    .double 1.0/3.0
