# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.globl jacobi1d
.type jacobi1d,@function

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r15      # tsteps
    movq    %rsi, %r14      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # B

    leaq    -1(%r14), %rbx  # bx = n-1 (end index, exclusive)

    movq    $0x3FD5555555555555, %rax  # 1/3.0
    movq    %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

.Ltstep_loop:
    # Phase 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3  for i in [1, n-2]
    movq    $1, %r8
    movq    %rbx, %r9
    subq    %r8, %r9        # number of elements = (n-1) - 1 = n-2
    cmpq    $4, %r9
    jl      .Lphase1_scalar_setup

    # vectorized: process 4 doubles at a time
.Lphase1_vec_loop:
    movq    %rbx, %r10
    subq    %r8, %r10       # remaining = (n-1) - i
    cmpq    $4, %r10
    jl      .Lphase1_scalar_setup

    vmovupd -8(%r12,%r8,8), %ymm0   # A[i-1..i+2]
    vmovupd (%r12,%r8,8), %ymm1     # A[i..i+3]
    vmovupd 8(%r12,%r8,8), %ymm2    # A[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r8,8)

    addq    $4, %r8
    jmp     .Lphase1_vec_loop

.Lphase1_scalar_setup:
.Lphase1_scalar_loop:
    cmpq    %rbx, %r8
    jge     .Lphase1_done

    movsd   -8(%r12,%r8,8), %xmm0
    addsd   (%r12,%r8,8), %xmm0
    addsd   8(%r12,%r8,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r13,%r8,8)

    incq    %r8
    jmp     .Lphase1_scalar_loop

.Lphase1_done:

    # Phase 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3  for i in [1, n-2]
    movq    $1, %r8

    cmpq    $4, %r9
    jl      .Lphase2_scalar_setup

.Lphase2_vec_loop:
    movq    %rbx, %r10
    subq    %r8, %r10
    cmpq    $4, %r10
    jl      .Lphase2_scalar_setup

    vmovupd -8(%r13,%r8,8), %ymm0
    vmovupd (%r13,%r8,8), %ymm1
    vmovupd 8(%r13,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r8,8)

    addq    $4, %r8
    jmp     .Lphase2_vec_loop

.Lphase2_scalar_setup:
.Lphase2_scalar_loop:
    cmpq    %rbx, %r8
    jge     .Lphase2_done

    movsd   -8(%r13,%r8,8), %xmm0
    addsd   (%r13,%r8,8), %xmm0
    addsd   8(%r13,%r8,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%r8,8)

    incq    %r8
    jmp     .Lphase2_scalar_loop

.Lphase2_done:

    decq    %r15
    jnz     .Ltstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
