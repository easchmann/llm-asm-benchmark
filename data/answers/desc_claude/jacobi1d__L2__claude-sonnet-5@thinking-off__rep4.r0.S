# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each step:
#   B_i = (A_{i-1} + A_i + A_{i+1}) / 3   for i = 1 .. n-2
#   A_i = (B_{i-1} + B_i + B_{i+1}) / 3   for i = 1 .. n-2

.text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Check basic validity: need n >= 3, tsteps >= 1 (guaranteed by spec)
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # count = n - 2  (number of interior elements, indices 1..n-2)
    movq    %r13, %rbx
    subq    $2, %rbx
    cmpq    $1, %rbx
    jl      .Ldone          # if n-2 < 1, nothing to do (n < 3 shouldn't happen, but guard)

    testq   %r12, %r12
    jle     .Ldone

    vbroadcastsd .Lthird(%rip), %ymm0   # ymm0 = 1/3 broadcast

.Ltstep_loop:
    # ---- Pass 1: B_i = (A_{i-1} + A_i + A_{i+1}) / 3, i = 1..n-2 ----
    movq    $1, %rax        # i = 1

    # process 4 doubles at a time while possible
.Lpass1_vec_loop:
    movq    %rbx, %rcx
    addq    $1, %rcx        # last valid i is n-2 = rbx (count = n-2, indices 1..rbx)
    # i+4 <= rbx+1  => i+3 <= rbx
    movq    %rax, %rdx
    addq    $3, %rdx
    cmpq    %rbx, %rdx
    jg      .Lpass1_scalar

    # load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    leaq    -8(%r14,%rax,8), %rsi   # &A[i-1]
    vmovupd (%rsi), %ymm1            # A[i-1..i+2]
    vmovupd 8(%rsi), %ymm2           # A[i..i+3]
    vmovupd 16(%rsi), %ymm3          # A[i+1..i+4]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4

    leaq    (%r15,%rax,8), %rdi
    vmovupd %ymm4, (%rdi)

    addq    $4, %rax
    jmp     .Lpass1_vec_loop

.Lpass1_scalar:
    cmpq    %rbx, %rax
    jg      .Lpass1_done

    movsd   -8(%r14,%rax,8), %xmm1
    addsd   (%r14,%rax,8), %xmm1
    addsd   8(%r14,%rax,8), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    movsd   %xmm1, (%r15,%rax,8)

    incq    %rax
    jmp     .Lpass1_scalar

.Lpass1_done:

    # ---- Pass 2: A_i = (B_{i-1} + B_i + B_{i+1}) / 3, i = 1..n-2 ----
    movq    $1, %rax

.Lpass2_vec_loop:
    movq    %rax, %rdx
    addq    $3, %rdx
    cmpq    %rbx, %rdx
    jg      .Lpass2_scalar

    leaq    -8(%r15,%rax,8), %rsi
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vmovupd 16(%rsi), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4

    leaq    (%r14,%rax,8), %rdi
    vmovupd %ymm4, (%rdi)

    addq    $4, %rax
    jmp     .Lpass2_vec_loop

.Lpass2_scalar:
    cmpq    %rbx, %rax
    jg      .Lpass2_done

    movsd   -8(%r15,%rax,8), %xmm1
    addsd   (%r15,%rax,8), %xmm1
    addsd   8(%r15,%rax,8), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    movsd   %xmm1, (%r14,%rax,8)

    incq    %rax
    jmp     .Lpass2_scalar

.Lpass2_done:

    decq    %r12
    jnz     .Ltstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.section .rodata
.align 8
.Lthird:
    .quad 0x3FD5555555555555   # 1.0/3.0 in double
