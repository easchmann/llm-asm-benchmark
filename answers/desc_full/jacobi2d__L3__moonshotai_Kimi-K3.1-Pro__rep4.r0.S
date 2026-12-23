    .section .rodata
    .p2align 3
.LC_two_tenths:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * rdi = tsteps
     * rsi initially = n, later n - 2
     * r8/r9 = current source/destination matrices
     * r10 = row stride in bytes, r11 = negated row stride
     */
    movq    %rdx, %r8
    movq    %rcx, %r9
    leaq    (,%rsi,8), %r10
    movq    %r10, %r11
    negq    %r11
    leaq    -2(%rsi), %rsi

    vbroadcastsd .LC_two_tenths(%rip), %ymm7

.Ltime_loop:
    /* Each time step consists of A -> B followed by B -> A. */
    movl    $2, %ebx

.Lsweep:
    /* Start at row 1, column 1 in each matrix. */
    leaq    8(%r8,%r10), %r12
    leaq    8(%r9,%r10), %r13
    movq    %rsi, %r15              /* Number of interior rows. */

.Lrow_loop:
    movq    %rsi, %r14              /* Number of interior columns left. */

.Lvector_test:
    cmpq    $4, %r14
    jl      .Lscalar_test

    /* Four adjacent interior elements. */
    vmovupd (%r12), %ymm0           /* Center. */
    vaddpd  -8(%r12), %ymm0, %ymm0  /* Left. */
    vaddpd  8(%r12), %ymm0, %ymm0   /* Right. */
    vaddpd  (%r12,%r10), %ymm0, %ymm0  /* Down. */
    vaddpd  (%r12,%r11), %ymm0, %ymm0  /* Up. */
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)

    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %r14
    jmp     .Lvector_test

.Lscalar_test:
    testq   %r14, %r14
    jz      .Lnext_row

.Lscalar_loop:
    vmovsd  (%r12), %xmm0
    vaddsd  -8(%r12), %xmm0, %xmm0
    vaddsd  8(%r12), %xmm0, %xmm0
    vaddsd  (%r12,%r10), %xmm0, %xmm0
    vaddsd  (%r12,%r11), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)

    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Lscalar_loop

.Lnext_row:
    /*
     * The pointers now address column n-1.  Advancing two doubles
     * skips that border element and the next row's column 0 element.
     */
    addq    $16, %r12
    addq    $16, %r13
    decq    %r15
    jnz     .Lrow_loop

    /* The completed destination becomes the next sweep's source. */
    xchgq   %r8, %r9
    decl    %ebx
    jnz     .Lsweep

    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
