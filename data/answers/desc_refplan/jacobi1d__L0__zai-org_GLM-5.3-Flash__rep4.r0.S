# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Computes, for each of tsteps iterations:
#   B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3.0
#
# Implemented as 2*tsteps "half-steps", each producing the destination
# array from the source array; source and destination pointers are
# swapped between half-steps, so after an even number of half-steps
# both A and B hold their updated values, as required.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only AVX (no AVX-512), no calls, no callee-saved registers.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

    .section .rodata
    .align  32
.LC0:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .text
jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A (first source), %rcx = B (first dest)
    addq    %rdi, %rdi              # rdi = 2 * tsteps half-steps
    leaq    -2(%rsi), %r8           # r8 = n - 2
    andq    $-4, %r8                # r8 = (n - 2) & -4
    addq    $1, %r8                 # r8 = 1 + ((n-2) & -4): end of vector part
    leaq    -1(%rsi), %r9           # r9 = n - 1: end of interior part
    vbroadcastsd .LC0(%rip), %ymm2  # ymm2 = {3.0, 3.0, 3.0, 3.0}

.Louter:
    testq   %rdi, %rdi
    je      .Ldone

    movq    $1, %rax                # i = 1

.Lvec:                              # vector part: i while i < r8, step 4
    cmpq    %r8, %rax
    jae     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0  # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1    # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvec

.Lscalar:                           # scalar part: i while i < n - 1
    cmpq    %r9, %rax
    jae     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0     # / 3.0
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    incq    %rax
    jmp     .Lscalar

.Lswap:                             # swap source and destination pointers
    movq    %rdx, %r10
    movq    %rcx, %rdx
    movq    %r10, %rcx
    decq    %rdi
    jmp     .Louter

.Ldone:
    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    # Section type annotations (no-ops, but keep the ABI clean)
    .section .note.GNU-stack,"",@progbits
