# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Arguments (System V AMD64 ABI):
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Repeats tsteps times:
#   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
#   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3

    .section .rodata
    .align 8
.Lthird:
    .double 0.33333333333333331483

    .section .text
    .globl jacobi1d
    .type jacobi1d,@function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret

    leaq    -2(%rsi), %r8      # r8 = number of interior elements (n-2)
    testq   %r8, %r8
    jle     .Lret

    vbroadcastsd .Lthird(%rip), %ymm0   # ymm0 = {1/3, 1/3, 1/3, 1/3}

.Louter:
    # ---------------- pass 1: B[1..n-2] = avg(A[i-1],A[i],A[i+1]) ----------------
    movq    %r8, %rax
    leaq    8(%rdx), %r9       # r9 -> &A[1]  (source, "center")
    leaq    8(%rcx), %r10      # r10 -> &B[1] (destination)

.Lp1_vec:
    cmpq    $4, %rax
    jl      .Lp1_scalar
    vmovupd -8(%r9), %ymm1     # A[i-1 .. i+2]
    vmovupd  (%r9), %ymm2      # A[i   .. i+3]
    vmovupd  8(%r9), %ymm3     # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq    $32, %r9
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lp1_vec

.Lp1_scalar:
    testq   %rax, %rax
    jle     .Lp1_done
.Lp1_sloop:
    movsd   -8(%r9), %xmm1
    addsd    (%r9), %xmm1
    addsd    8(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)
    addq    $8, %r9
    addq    $8, %r10
    decq    %rax
    jnz     .Lp1_sloop
.Lp1_done:

    # ---------------- pass 2: A[1..n-2] = avg(B[i-1],B[i],B[i+1]) ----------------
    movq    %r8, %rax
    leaq    8(%rcx), %r9       # r9 -> &B[1]  (source, "center")
    leaq    8(%rdx), %r10      # r10 -> &A[1] (destination)

.Lp2_vec:
    cmpq    $4, %rax
    jl      .Lp2_scalar
    vmovupd -8(%r9), %ymm1     # B[i-1 .. i+2]
    vmovupd  (%r9), %ymm2      # B[i   .. i+3]
    vmovupd  8(%r9), %ymm3     # B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)
    addq    $32, %r9
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lp2_vec

.Lp2_scalar:
    testq   %rax, %rax
    jle     .Lp2_done
.Lp2_sloop:
    movsd   -8(%r9), %xmm1
    addsd    (%r9), %xmm1
    addsd    8(%r9), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)
    addq    $8, %r9
    addq    $8, %r10
    decq    %rax
    jnz     .Lp2_sloop
.Lp2_done:

    decq    %rdi
    jnz     .Louter

.Lret:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
