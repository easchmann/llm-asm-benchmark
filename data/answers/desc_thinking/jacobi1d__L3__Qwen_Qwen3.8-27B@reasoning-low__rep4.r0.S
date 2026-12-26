    .text
    .globl jacobi1d
    .type jacobi1d, @function
    .align 16

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

    movq    %rdi, %r12        # r12 = tsteps
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = B

    movq    %rsi, %r13
    subq    $2, %r13          # r13 = n - 2 (number of interior elements)

    # Precompute 1/3
    movsd   .Lone_third(%rip), %xmm3
    vmovddup %xmm3, %ymm4     # ymm4 = [1/3, 1/3, 1/3, 1/3]

.Louter:
    # ===== First half: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 =====
    movq    %r13, %rcx
    shrq    $2, %rcx          # rcx = (n-2) / 4  (AVX iterations)
    movq    %r13, %rax
    andq    $3, %rax          # rax = (n-2) % 4  (scalar remainder)

    leaq    (%r14), %r8       # r8 = &A[0]  (load base for i=1: need A[0])
    leaq    8(%r15), %r9      # r9 = &B[1]  (store base for i=1)

    testq   %rcx, %rcx
    jz      .Lskip_avx1
.Lavx1:
    vmovupd  (%r8),   %ymm0   # A[i-1 .. i+2]
    vmovupd  8(%r8),  %ymm1   # A[i   .. i+3]
    vmovupd  16(%r8), %ymm2   # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm4, %ymm0, %ymm0
    vmovupd  %ymm0, (%r9)
    addq     $32, %r8
    addq     $32, %r9
    decq     %rcx
    jnz      .Lavx1
.Lskip_avx1:
    vzeroupper

    # Scalar remainder
    testq   %rax, %rax
    jz      .Lskip_rem1
.Lrem1:
    movsd   (%r8),   %xmm0
    movsd   8(%r8),  %xmm1
    movsd   16(%r8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Lrem1
.Lskip_rem1:

    # ===== Second half: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 =====
    movq    %r13, %rcx
    shrq    $2, %rcx
    movq    %r13, %rax
    andq    $3, %rax

    leaq    (%r15), %r8       # r8 = &B[0]
    leaq    8(%r14), %r9      # r9 = &A[1]

    testq   %rcx, %rcx
    jz      .Lskip_avx2
.Lavx2:
    vmovupd  (%r8),   %ymm0   # B[i-1 .. i+2]
    vmovupd  8(%r8),  %ymm1   # B[i   .. i+3]
    vmovupd  16(%r8), %ymm2   # B[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vmulpd   %ymm4, %ymm0, %ymm0
    vmovupd  %ymm0, (%r9)
    addq     $32, %r8
    addq     $32, %r9
    decq     %rcx
    jnz      .Lavx2
.Lskip_avx2:
    vzeroupper

    # Scalar remainder
    testq   %rax, %rax
    jz      .Lskip_rem2
.Lrem2:
    movsd   (%r8),   %xmm0
    movsd   8(%r8),  %xmm1
    movsd   16(%r8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Lrem2
.Lskip_rem2:

    decq    %r12
    jnz     .Louter

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lone_third:
    .quad   0x3FD5555555555555   # 1.0/3.0 in IEEE 754 double

    .size jacobi1d, .-jacobi1d
