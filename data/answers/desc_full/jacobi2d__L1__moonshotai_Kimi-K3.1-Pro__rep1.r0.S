    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .text

/* Compute one complete interior sweep from \src to \dst. */
    .macro STENCIL_PASS src, dst
    leaq    8(\src,%r8), %rax       /* src[1][1] */
    leaq    8(\dst,%r8), %rbx       /* dst[1][1] */
    movq    %rsi, %r11
    subq    $2, %r11                /* number of interior rows */

.Lrow_loop\@:
    movq    %rsi, %r10
    subq    $2, %r10                /* number of interior columns left */

.Lvector_test\@:
    cmpq    $4, %r10
    jl      .Lscalar_test\@

    vmovupd (%rax), %ymm0           /* center */
    vaddpd  -8(%rax), %ymm0, %ymm0  /* left */
    vaddpd  8(%rax), %ymm0, %ymm0   /* right */
    vaddpd  (%rax,%r8), %ymm0, %ymm0
    vaddpd  (%rax,%r9), %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)

    addq    $32, %rax
    addq    $32, %rbx
    subq    $4, %r10
    jmp     .Lvector_test\@

.Lscalar_test\@:
    testq   %r10, %r10
    jz      .Lrow_done\@

.Lscalar_loop\@:
    vmovsd  (%rax), %xmm0
    vaddsd  -8(%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vaddsd  (%rax,%r8), %xmm0, %xmm0
    vaddsd  (%rax,%r9), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)

    addq    $8, %rax
    addq    $8, %rbx
    decq    %r10
    jnz     .Lscalar_loop\@

.Lrow_done\@:
    /* Skip the right border of this row and the left border of the next. */
    addq    $16, %rax
    addq    $16, %rbx
    decq    %r11
    jnz     .Lrow_loop\@
    .endm

    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx

    movq    %rsi, %r8
    shlq    $3, %r8                 /* row stride in bytes */
    movq    %r8, %r9
    negq    %r9                     /* negative row stride */

    vbroadcastsd .LC0(%rip), %ymm3  /* 0.2 in every lane */

.Ltime_loop:
    STENCIL_PASS %rdx, %rcx         /* A -> B */
    STENCIL_PASS %rcx, %rdx         /* B -> A */

    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
