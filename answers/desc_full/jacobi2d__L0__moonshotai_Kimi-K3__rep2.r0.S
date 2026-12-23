    .macro stencil_pass src, dst
        movq    %r12, %rdi

        leaq    8(\src), %r8
        leaq    8(\src,%r13), %r9
        leaq    8(\src,%r13,2), %r11
        leaq    8(\dst,%r13), %r10

.Lstencil_row\@:
        movq    %r12, %rax
        shrq    $2, %rax
        movq    %r12, %rcx
        andq    $3, %rcx
        xorq    %rdx, %rdx

        testq   %rax, %rax
        je      .Lstencil_tail\@

.Lstencil_vector\@:
        vmovupd (%r9,%rdx), %ymm0
        vaddpd  -8(%r9,%rdx), %ymm0, %ymm0
        vaddpd  8(%r9,%rdx), %ymm0, %ymm0
        vaddpd  (%r11,%rdx), %ymm0, %ymm0
        vaddpd  (%r8,%rdx), %ymm0, %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rdx)

        addq    $32, %rdx
        subq    $1, %rax
        jne     .Lstencil_vector\@

.Lstencil_tail\@:
        testq   %rcx, %rcx
        je      .Lstencil_next_row\@

.Lstencil_scalar\@:
        vmovsd  (%r9,%rdx), %xmm0
        vaddsd  -8(%r9,%rdx), %xmm0, %xmm0
        vaddsd  8(%r9,%rdx), %xmm0, %xmm0
        vaddsd  (%r11,%rdx), %xmm0, %xmm0
        vaddsd  (%r8,%rdx), %xmm0, %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rdx)

        addq    $8, %rdx
        subq    $1, %rcx
        jne     .Lstencil_scalar\@

.Lstencil_next_row\@:
        addq    %r13, %r8
        addq    %r13, %r9
        addq    %r13, %r10
        addq    %r13, %r11

        subq    $1, %rdi
        jne     .Lstencil_row\@
    .endm

    .section .rodata.cst8, "aM", @progbits, 8
    .align 8
.Lpoint_two:
    .double 0.2

    .text
    .p2align 4
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    /* System V arguments:
       rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* remaining time steps */
    movq    %rsi, %r12
    subq    $2, %r12            /* number of interior rows/columns */
    leaq    0(,%rsi,8), %r13    /* row stride in bytes */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    vbroadcastsd .Lpoint_two(%rip), %ymm7

    testq   %rbx, %rbx
    jle     .Ljacobi_done

.Ljacobi_time_loop:
    stencil_pass %r14, %r15     /* B <- f(A) */
    stencil_pass %r15, %r14     /* A <- f(B) */

    subq    $1, %rbx
    jne     .Ljacobi_time_loop

.Ljacobi_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack, "", @progbits
