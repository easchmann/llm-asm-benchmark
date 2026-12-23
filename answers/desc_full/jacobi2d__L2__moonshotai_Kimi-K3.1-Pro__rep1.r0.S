.section .rodata
.p2align 3
.Lconst_point_two:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d, @function
.p2align 4
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12              /* r12 = A */
    movq    %rcx, %r13              /* r13 = B */
    movq    %rdi, %rbx              /* rbx = remaining time steps */

    movq    %rsi, %r14
    salq    $3, %r14                /* r14 = row stride in bytes */
    leaq    -2(%rsi), %r15          /* r15 = n-2 interior rows/columns */

    vbroadcastsd .Lconst_point_two(%rip), %ymm7

.Ltime_step:
    /*
     * Compute the interior of B from A.
     * r9  = byte offset of A[i,1] / B[i,1]
     * rax = byte offset of the current element
     * r10 = number of columns remaining in this row
     */
    movq    %r14, %r9
    addq    $8, %r9
    movq    %r15, %rsi

.Lb_row:
    movq    %r9, %rax
    movq    %r15, %r10

.Lb_vector_test:
    cmpq    $4, %r10
    jl      .Lb_scalar_test

    vmovupd (%r12,%rax), %ymm0       /* center */
    vmovupd -8(%r12,%rax), %ymm1     /* left */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r12,%rax), %ymm1      /* right */
    vaddpd  %ymm1, %ymm0, %ymm0

    leaq    (%rax,%r14), %r11
    vmovupd (%r12,%r11), %ymm1       /* down */
    vaddpd  %ymm1, %ymm0, %ymm0

    movq    %rax, %r11
    subq    %r14, %r11
    vmovupd (%r12,%r11), %ymm1       /* up */
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax)

    addq    $32, %rax
    subq    $4, %r10
    jmp     .Lb_vector_test

.Lb_scalar_test:
    testq   %r10, %r10
    jz      .Lb_row_done

.Lb_scalar_loop:
    vmovsd  (%r12,%rax), %xmm0
    vaddsd  -8(%r12,%rax), %xmm0, %xmm0
    vaddsd  8(%r12,%rax), %xmm0, %xmm0

    leaq    (%rax,%r14), %r11
    vaddsd  (%r12,%r11), %xmm0, %xmm0

    movq    %rax, %r11
    subq    %r14, %r11
    vaddsd  (%r12,%r11), %xmm0, %xmm0

    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax)

    addq    $8, %rax
    decq    %r10
    jnz     .Lb_scalar_loop

.Lb_row_done:
    addq    %r14, %r9
    decq    %rsi
    jnz     .Lb_row

    /* Compute the interior of A from the newly completed B. */
    movq    %r14, %r9
    addq    $8, %r9
    movq    %r15, %rsi

.La_row:
    movq    %r9, %rax
    movq    %r15, %r10

.La_vector_test:
    cmpq    $4, %r10
    jl      .La_scalar_test

    vmovupd (%r13,%rax), %ymm0
    vmovupd -8(%r13,%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r13,%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    leaq    (%rax,%r14), %r11
    vmovupd (%r13,%r11), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    movq    %rax, %r11
    subq    %r14, %r11
    vmovupd (%r13,%r11), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax)

    addq    $32, %rax
    subq    $4, %r10
    jmp     .La_vector_test

.La_scalar_test:
    testq   %r10, %r10
    jz      .La_row_done

.La_scalar_loop:
    vmovsd  (%r13,%rax), %xmm0
    vaddsd  -8(%r13,%rax), %xmm0, %xmm0
    vaddsd  8(%r13,%rax), %xmm0, %xmm0

    leaq    (%rax,%r14), %r11
    vaddsd  (%r13,%r11), %xmm0, %xmm0

    movq    %rax, %r11
    subq    %r14, %r11
    vaddsd  (%r13,%r11), %xmm0, %xmm0

    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax)

    addq    $8, %rax
    decq    %r10
    jnz     .La_scalar_loop

.La_row_done:
    addq    %r14, %r9
    decq    %rsi
    jnz     .La_row

    decq    %rbx
    jnz     .Ltime_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits
