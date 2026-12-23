    .section .rodata
    .p2align 5
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps remaining, rsi = n
    # rdx = A, rcx = B

.Ltime_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    leaq    8(%rdx), %r8           # &A[1]
    leaq    8(%rcx), %r9           # &B[1]
    movq    %rsi, %r10
    subq    $2, %r10               # number of interior elements

    cmpq    $4, %r10
    jl      .Lb_scalar

    .p2align 4
.Lb_vector:
    vmovupd -8(%r8), %ymm0         # A[i-1 .. i+2]
    vaddpd  (%r8), %ymm0, %ymm0    # + A[i .. i+3]
    vaddpd  8(%r8), %ymm0, %ymm0   # + A[i+1 .. i+4]
    vdivpd  .Lthree(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .Lb_vector

.Lb_scalar:
    testq   %r10, %r10
    jz      .Lb_done

.Lb_scalar_loop:
    vmovsd  -8(%r8), %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .Lb_scalar_loop

.Lb_done:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    leaq    8(%rcx), %r8           # &B[1]
    leaq    8(%rdx), %r9           # &A[1]
    movq    %rsi, %r10
    subq    $2, %r10

    cmpq    $4, %r10
    jl      .La_scalar

    .p2align 4
.La_vector:
    vmovupd -8(%r8), %ymm0         # B[i-1 .. i+2]
    vaddpd  (%r8), %ymm0, %ymm0    # + B[i .. i+3]
    vaddpd  8(%r8), %ymm0, %ymm0   # + B[i+1 .. i+4]
    vdivpd  .Lthree(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .La_vector

.La_scalar:
    testq   %r10, %r10
    jz      .La_done

.La_scalar_loop:
    vmovsd  -8(%r8), %xmm0
    vaddsd  (%r8), %xmm0, %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vdivsd  .Lthree(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .La_scalar_loop

.La_done:
    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
