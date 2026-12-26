# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step:
#   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
#
# n >= 3, tsteps >= 1.

.section .rodata
.align 8
.Lthird:
    .double 0.33333333333333331483

.text
.globl jacobi1d
.type jacobi1d,@function

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save args
    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # count = n - 2  (number of interior elements, indices 1..n-2)
    movq    %r14, %rbx
    subq    $2, %rbx
    testq   %rbx, %rbx
    jle     .Ldone_all        # if n-2 <= 0, nothing to do (n>=3 guarantees >=1, but be safe)

    movsd   .Lthird(%rip), %xmm15   # broadcast constant 1/3 scalar
    vbroadcastsd .Lthird(%rip), %ymm14  # 1/3 in all 4 lanes

    xorq    %r11, %r11        # time step counter

.Ltime_loop:
    cmpq    %r15, %r11
    jge     .Ldone_all

    # ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ----
    movq    $1, %r8           # i = 1
    movq    %rbx, %r9         # count of elements = n-2
    # process in AVX2 chunks of 4 doubles while remaining >= 4
.Lphase1_vec:
    movq    %r14, %r10
    subq    $1, %r10          # r10 = n-1 (exclusive upper bound for i, i <= n-2)
    # remaining = n-1 - i
    movq    %r10, %rax
    subq    %r8, %rax         # rax = (n-1) - i  = number of remaining iterations
    cmpq    $4, %rax
    jl      .Lphase1_scalar

    # load A[i-1 .. i+2], A[i .. i+3], A[i+1 .. i+4]
    leaq    -8(%r12,%r8,8), %rcx     # &A[i-1]
    vmovupd (%rcx), %ymm0             # A[i-1..i+2]
    vmovupd 8(%rcx), %ymm1            # A[i..i+3]
    vmovupd 16(%rcx), %ymm2           # A[i+1..i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    leaq    (%r13,%r8,8), %rdx        # &B[i]
    vmovupd %ymm3, (%rdx)

    addq    $4, %r8
    jmp     .Lphase1_vec

.Lphase1_scalar:
    # scalar tail: i from current r8 up to n-2 inclusive
    movq    %r14, %r10
    subq    $2, %r10          # r10 = n-2 (inclusive max index)
.Lphase1_scalar_loop:
    cmpq    %r10, %r8
    jg      .Lphase1_done
    leaq    -8(%r12,%r8,8), %rax     # &A[i-1]
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    leaq    (%r13,%r8,8), %rax
    movsd   %xmm0, (%rax)
    incq    %r8
    jmp     .Lphase1_scalar_loop
.Lphase1_done:

    # ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ----
    movq    $1, %r8
.Lphase2_vec:
    movq    %r14, %r10
    subq    $1, %r10
    movq    %r10, %rax
    subq    %r8, %rax
    cmpq    $4, %rax
    jl      .Lphase2_scalar

    leaq    -8(%r13,%r8,8), %rcx     # &B[i-1]
    vmovupd (%rcx), %ymm0
    vmovupd 8(%rcx), %ymm1
    vmovupd 16(%rcx), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    leaq    (%r12,%r8,8), %rdx       # &A[i]
    vmovupd %ymm3, (%rdx)

    addq    $4, %r8
    jmp     .Lphase2_vec

.Lphase2_scalar:
    movq    %r14, %r10
    subq    $2, %r10
.Lphase2_scalar_loop:
    cmpq    %r10, %r8
    jg      .Lphase2_done
    leaq    -8(%r13,%r8,8), %rax     # &B[i-1]
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    leaq    (%r12,%r8,8), %rax
    movsd   %xmm0, (%rax)
    incq    %r8
    jmp     .Lphase2_scalar_loop
.Lphase2_done:

    incq    %r11
    jmp     .Ltime_loop

.Ldone_all:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size jacobi1d, .-jacobi1d
