    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lreturn

    /* r11 = number of interior elements: n - 2 */
    movq    %rsi, %r11
    subq    $2, %r11

    /* All lanes contain 3.0; the low lane is also used by scalar code. */
    vbroadcastsd .LCthree(%rip), %ymm3

.Ltime_step:
    /* First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3. */
    leaq    8(%rdx), %r8          /* &A[1] */
    leaq    8(%rcx), %r9          /* &B[1] */
    movq    %r11, %r10

.Lb_vector_loop:
    cmpq    $4, %r10
    jl      .Lb_tail

    vmovupd -8(%r8), %ymm0
    vaddpd  (%r8), %ymm0, %ymm0
    vaddpd  8(%r8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    jmp     .Lb_vector_loop

.Lb_tail:
    testq   %r10, %r10
    jz      .La_begin

.Lb_scalar_loop:
    vmovsd  -8(%r8), %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .Lb_scalar_loop

.La_begin:
    /* Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3. */
    leaq    8(%rcx), %r8          /* &B[1] */
    leaq    8(%rdx), %r9          /* &A[1] */
    movq    %r11, %r10

.La_vector_loop:
    cmpq    $4, %r10
    jl      .La_tail

    vmovupd -8(%r8), %ymm0
    vaddpd  (%r8), %ymm0, %ymm0
    vaddpd  8(%r8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    jmp     .La_vector_loop

.La_tail:
    testq   %r10, %r10
    jz      .Lstep_done

.La_scalar_loop:
    vmovsd  -8(%r8), %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .La_scalar_loop

.Lstep_done:
    decq    %rdi
    jnz     .Ltime_step

.Lreturn:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 3
.LCthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
