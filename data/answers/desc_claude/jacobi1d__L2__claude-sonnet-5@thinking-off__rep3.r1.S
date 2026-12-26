# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each step:
#   B_i = (A_{i-1} + A_i + A_{i+1}) / 3   for 1 <= i <= n-2
#   A_i = (B_{i-1} + B_i + B_{i+1}) / 3   for 1 <= i <= n-2

.globl jacobi1d
.type jacobi1d,@function

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # count of interior elements = n - 2
    movq    %rsi, %r8
    subq    $2, %r8
    cmpq    $1, %r8
    jl      .Ldone          # nothing to do if n-2 < 1

    movq    %rdi, %r15      # r15 = tsteps counter
    testq   %r15, %r15
    jle     .Ldone

    movq    %rdx, %r12      # r12 = A pointer
    movq    %rcx, %r13      # r13 = B pointer
    movq    %rsi, %r14      # r14 = n

    # broadcast 1/3 into ymm15 / xmm15
    movsd   .Lthird(%rip), %xmm15
    vbroadcastsd .Lthird(%rip), %ymm15

.Ltimestep_loop:
    # ---- Compute B_i = (A_{i-1}+A_i+A_{i+1})/3 for i=1..n-2 ----
    movq    $1, %r9              # r9 = i, starting index
    movq    %r14, %r10
    subq    $1, %r10             # r10 = n-1 (exclusive upper bound for i)

.Lb_loop_vec:
    # process 4 doubles at a time while (r10 - r9) >= 4
    movq    %r10, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      .Lb_loop_scalar

    # load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%r12,%r9,8), %ymm0   # A[i-1 .. i+2]
    vmovupd  0(%r12,%r9,8), %ymm1   # A[i   .. i+3]
    vmovupd  8(%r12,%r9,8), %ymm2   # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r9,8)

    addq    $4, %r9
    jmp     .Lb_loop_vec

.Lb_loop_scalar:
    cmpq    %r10, %r9
    jge     .Lb_done
    movsd   -8(%r12,%r9,8), %xmm0
    movsd    0(%r12,%r9,8), %xmm1
    movsd    8(%r12,%r9,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r13,%r9,8)
    incq    %r9
    jmp     .Lb_loop_scalar

.Lb_done:

    # ---- Compute A_i = (B_{i-1}+B_i+B_{i+1})/3 for i=1..n-2 ----
    movq    $1, %r9

.La_loop_vec:
    movq    %r10, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      .La_loop_scalar

    vmovupd -8(%r13,%r9,8), %ymm0
    vmovupd  0(%r13,%r9,8), %ymm1
    vmovupd  8(%r13,%r9,8), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%r9,8)

    addq    $4, %r9
    jmp     .La_loop_vec

.La_loop_scalar:
    cmpq    %r10, %r9
    jge     .La_done
    movsd   -8(%r13,%r9,8), %xmm0
    movsd    0(%r13,%r9,8), %xmm1
    movsd    8(%r13,%r9,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%r9,8)
    incq    %r9
    jmp     .La_loop_scalar

.La_done:
    decq    %r15
    jnz     .Ltimestep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 8
.Lthird:
    .quad 0x3FD5555555555555   # 1.0/3.0 in double precision
