# x86-64 assembly implementation of jacobi1d (AT&T syntax)
# void jacobi1d(long tsteps, long n, double *A, double *B)

    .text
    .globl jacobi1d
    .type jacobi1d, @function

# Constants
    .section .rodata
    .p2align 3
.Lone_third_s:
    .double 0.33333333333333333333   # 1/3 (scalar)

    .text

jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B

    # Interior count = n - 2
    leaq    -2(%r12), %r15      # r15 = n - 2

    # Load 1/3 into every element of ymm0
    vbroadcastsd .Lone_third_s, %ymm0

    # If tsteps == 0, finish (spec says at least 1, but safe)
    testq   %rbx, %rbx
    jz      .Ldone

.Ltstep_loop:
    # --- Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i=1..n-2 ---
    leaq    8(%r13), %r8        # r8 = &A[1]
    leaq    8(%r14), %r9        # r9 = &B[1]
    movq    %r15, %r10          # r10 = remaining interior count

    # Vectorised loop (4 doubles at a time)
.LB_vec:
    cmpq    $4, %r10
    jl      .LB_scalar
    vmovupd -8(%r8), %ymm1      # A[i-1 .. i+2]
    vmovupd (%r8), %ymm2        # A[i   .. i+3]
    vmovupd 8(%r8), %ymm3       # A[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)        # B[i .. i+3]
    addq    $32, %r8            # advance by 4 doubles
    addq    $32, %r9
    subq    $4, %r10
    jmp     .LB_vec

    # Scalar tail (0..3 remaining)
.LB_scalar:
    testq   %r10, %r10
    jz      .LB_done
.LB_scalar_loop:
    movsd   -8(%r8), %xmm1      # A[i-1]
    movsd   (%r8), %xmm2        # A[i]
    movsd   8(%r8), %xmm3       # A[i+1]
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   .Lone_third_s(%rip), %xmm1
    movsd   %xmm1, (%r9)        # B[i]
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .LB_scalar_loop
.LB_done:

    # --- Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i=1..n-2 ---
    leaq    8(%r14), %r8        # r8 = &B[1]
    leaq    8(%r13), %r9        # r9 = &A[1]
    movq    %r15, %r10          # remaining interior count

.LA_vec:
    cmpq    $4, %r10
    jl      .LA_scalar
    vmovupd -8(%r8), %ymm1      # B[i-1 .. i+2]
    vmovupd (%r8), %ymm2        # B[i   .. i+3]
    vmovupd 8(%r8), %ymm3       # B[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)        # A[i .. i+3]
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    jmp     .LA_vec

.LA_scalar:
    testq   %r10, %r10
    jz      .LA_done
.LA_scalar_loop:
    movsd   -8(%r8), %xmm1      # B[i-1]
    movsd   (%r8), %xmm2        # B[i]
    movsd   8(%r8), %xmm3       # B[i+1]
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   .Lone_third_s(%rip), %xmm1
    movsd   %xmm1, (%r9)        # A[i]
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .LA_scalar_loop
.LA_done:

    # Decrement tsteps and loop
    decq    %rbx
    jnz     .Ltstep_loop

.Ldone:
    # Clear upper parts of YMM registers (good practice before returning)
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
