    .text
    .arch .avx2
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    testq   %r12, %r12
    jle     .Lend

    leaq    -2(%r13), %r8       # m = n - 2
    vbroadcastsd .Lc_three(%rip), %ymm14   # ymm14 = {3,3,3,3}
    vmovsd  .Lc_three(%rip), %xmm3

.Louter:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    $1, %r9
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .Lb_scalar_start

.Lb_vector_loop:
    movq    %r9, %rdx
    shlq    $3, %rdx
    leaq    -8(%r14,%rdx), %rcx
    leaq    (%r14,%rdx), %rsi
    leaq    8(%r14,%rdx), %rdi

    vmovupd (%rcx), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r15,%rdx)

    addq    $4, %r9
    decq    %r10
    jnz     .Lb_vector_loop

.Lb_scalar_start:
    cmpq    %r8, %r9
    jg      .Lb_done

.Lb_scalar_loop:
    movq    %r9, %rdx
    shlq    $3, %rdx

    leaq    -8(%r14,%rdx), %rax
    vmovsd  (%rax), %xmm0

    leaq    (%r14,%rdx), %rax
    vmovsd  (%rax), %xmm1

    leaq    8(%r14,%rdx), %rax
    vmovsd  (%rax), %xmm2

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%r15,%rdx)

    incq    %r9
    cmpq    %r8, %r9
    jle     .Lb_scalar_loop

.Lb_done:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    $1, %r9
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .La_scalar_start

.La_vector_loop:
    movq    %r9, %rdx
    shlq    $3, %rdx

    leaq    -8(%r15,%rdx), %rcx
    leaq    (%r15,%rdx), %rsi
    leaq    8(%r15,%rdx), %rdi

    vmovupd (%rcx), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r14,%rdx)

    addq    $4, %r9
    decq    %r10
    jnz     .La_vector_loop

.La_scalar_start:
    cmpq    %r8, %r9
    jg      .La_done

.La_scalar_loop:
    movq    %r9, %rdx
    shlq    $3, %rdx

    leaq    -8(%r15,%rdx), %rax
    vmovsd  (%rax), %xmm0

    leaq    (%r15,%rdx), %rax
    vmovsd  (%rax), %xmm1

    leaq    8(%r15,%rdx), %rax
    vmovsd  (%rax), %xmm2

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%rdx)

    incq    %r9
    cmpq    %r8, %r9
    jle     .La_scalar_loop

.La_done:
    decq    %r12
    jnz     .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lc_three:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
