# void jacobi2d(long tsteps, long n, double *A, double *B)
# repeats tsteps times: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j])
# for interior 1<=i,j<=n-2, then the same from B back into A.
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # a full step is two half-steps (A->B, then B->A)
    addq    %rdi, %rdi                      # rdi = 2 * tsteps half-steps

    vbroadcastsd .Ltenth(%rip), %ymm15      # ymm15 = 0.2 in all lanes

    movq    %rsi, %r13
    shlq    $3, %r13                        # r13 = 8*n (row stride in bytes)
    decq    %rsi                            # rsi = n - 1

    leaq    -1(%rsi), %rax                  # n - 2
    andq    $-4, %rax
    incq    %rax                            # rax = 1 + ((n-2) & ~3) = end of vector part

.Lhalf:
    # row pointers for this half-step: src = rdx, dest = rcx
    movq    %rdx, %rbx                      # rbx  = src row i-1
    leaq    (%rdx,%r13), %r10               # r10  = src row i
    leaq    (%rdx,%r13,2), %r12             # r12  = src row i+1
    leaq    (%rcx,%r13), %r11               # r11  = dst row i

    movq    $1, %r8                         # i = 1
.Lrow:
    movq    $1, %r9                         # j = 1
    cmpq    %rax, %r9
    jae     .Lscalar

.Lvec:
    vmovupd (%r10,%r9,8), %ymm0             # centre
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    # + left
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0     # + right
    vmovupd (%rbx,%r9,8), %ymm1             # up
    vaddpd  %ymm1, %ymm0, %ymm0             # + up
    vmovupd (%r12,%r9,8), %ymm1             # down
    vaddpd  %ymm1, %ymm0, %ymm0             # + down
    vmulpd  %ymm15, %ymm0, %ymm0            # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lvec

.Lscalar:
    cmpq    %rsi, %r9                       # while j < n-1
    jae     .Lrowdone
.Lsc:
    vmovsd  (%r10,%r9,8), %xmm0             # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0    # + left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0     # + right
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0      # + up
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0      # + down
    vmulsd  %xmm15, %xmm0, %xmm0            # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)
    incq    %r9
    cmpq    %rsi, %r9
    jb      .Lsc

.Lrowdone:
    addq    %r13, %rbx
    addq    %r13, %r10
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    cmpq    %rsi, %r8                       # while i < n-1
    jb      .Lrow

    # swap source and destination arrays for the next half-step
    movq    %rdx, %r9
    movq    %rcx, %rdx
    movq    %r9, %rcx

    decq    %rdi
    jnz     .Lhalf

    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Ltenth:
    .double 0.2
