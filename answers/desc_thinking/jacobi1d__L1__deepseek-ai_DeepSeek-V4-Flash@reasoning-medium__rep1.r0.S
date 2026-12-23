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
    vbroadcastsd .Lc_third(%rip), %ymm15   # ymm15 = {1/3, 1/3, 1/3, 1/3}

.Louter:
    # --------------------------
    # B[i] = (A[i-1]+A[i]+A[i+1])/3
    # --------------------------
    movq    $1, %r9             # i = 1
    movq    %r8, %r10
    shrq    $2, %r10            # r10 = m / 4
    testq   %r10, %r10
    jz      .Lb_scalar_start

.Lb_vector_loop:
    movq    %r9, %rdx
    shlq    $3, %rdx            # rdx = i*8
    leaq    -8(%r14,%rdx), %rcx # A[i-1]
    leaq    (%r14,%rdx), %rsi   # A[i]
    leaq    8(%r14,%rdx), %rdi  # A[i+1]
    vmovupd (%rcx), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    movq    %r15, %rax
    vmovupd %ymm0, (%rax,%rdx)  # store B[i..i+3]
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
    vmovsd  (%rax), %xmm0       # A[i-1]
    leaq    (%r14,%rdx), %rax
    vmovsd  (%rax), %xmm1       # A[i]
    leaq    8(%r14,%rdx), %rax
    vmovsd  (%rax), %xmm2       # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  .Lc_third(%rip), %xmm3
    vmulsd  %xmm3, %xmm0, %xmm0
    movq    %r15, %rax
    vmovsd  %xmm0, (%rax,%rdx)  # store B[i]
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lb_scalar_loop
.Lb_done:

    # --------------------------
    # A[i] = (B[i-1]+B[i]+B[i+1])/3
    # --------------------------
    movq    $1, %r9
    movq    %r8, %r10
    shrq    $2, %r10
    testq   %r10, %r10
    jz      .La_scalar_start

.La_vector_loop:
    movq    %r9, %rdx
    shlq    $3, %rdx
    leaq    -8(%r15,%rdx), %rcx # B[i-1]
    leaq    (%r15,%rdx), %rsi   # B[i]
    leaq    8(%r15,%rdx), %rdi  # B[i+1]
    vmovupd (%rcx), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    movq    %r14, %rax
    vmovupd %ymm0, (%rax,%rdx)  # store A[i..i+3]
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
    vmovsd  (%rax), %xmm0       # B[i-1]
    leaq    (%r15,%rdx), %rax
    vmovsd  (%rax), %xmm1       # B[i]
    leaq    8(%r15,%rdx), %rax
    vmovsd  (%rax), %xmm2       # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  .Lc_third(%rip), %xmm3
    vmulsd  %xmm3, %xmm0, %xmm0
    movq    %r14, %rax
    vmovsd  %xmm0, (%rax,%rdx)  # store A[i]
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

    .section .rodata
    .align 8
.Lc_third:
    .double 0.33333333333333333333

    .section .note.GNU-stack,"",@progbits
    .size jacobi1d, .-jacobi1d
