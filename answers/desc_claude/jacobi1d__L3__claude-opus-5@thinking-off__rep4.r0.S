    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   for i in 1..n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i in 1..n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret
    cmpq    $3, %rsi
    jl      .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12              # tsteps
    movq    %rdx, %rbx              # A
    movq    %rcx, %rbp              # B
    leaq    -2(%rsi), %r13          # r13 = n-2 = number of interior points (>=1)

    vbroadcastsd .Lthree(%rip), %ymm15

.Ltstep:
    # ---------------- pass 1: A -> B ----------------
    movq    %rbx, %r14              # src
    movq    %rbp, %rsi              # dst
    movq    %r13, %rcx
    xorl    %eax, %eax

    cmpq    $4, %rcx
    jb      .Lp1_tail
.Lp1_vec:
    leaq    (%r14,%rax,8), %r9      # &src[i-1], i = rax+1
    vmovupd   (%r9), %ymm0          # src[i-1 .. i+2]
    vmovupd  8(%r9), %ymm1          # src[i   .. i+3]
    vmovupd 16(%r9), %ymm2          # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    leaq    (%rsi,%rax,8), %r10
    vmovupd %ymm0, 8(%r10)          # &dst[i]
    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lp1_vec

.Lp1_tail:
    testq   %rcx, %rcx
    je      .Lp1_done
.Lp1_scalar:
    leaq    (%r14,%rax,8), %r9
    vmovsd    (%r9), %xmm0
    vaddsd   8(%r9), %xmm0, %xmm0
    vaddsd  16(%r9), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    leaq    (%rsi,%rax,8), %r10
    vmovsd  %xmm0, 8(%r10)
    incq    %rax
    decq    %rcx
    jne     .Lp1_scalar
.Lp1_done:

    # ---------------- pass 2: B -> A ----------------
    movq    %rbp, %r14              # src
    movq    %rbx, %rsi              # dst
    movq    %r13, %rcx
    xorl    %eax, %eax

    cmpq    $4, %rcx
    jb      .Lp2_tail
.Lp2_vec:
    leaq    (%r14,%rax,8), %r9
    vmovupd   (%r9), %ymm0
    vmovupd  8(%r9), %ymm1
    vmovupd 16(%r9), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    leaq    (%rsi,%rax,8), %r10
    vmovupd %ymm0, 8(%r10)
    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lp2_vec

.Lp2_tail:
    testq   %rcx, %rcx
    je      .Lp2_done
.Lp2_scalar:
    leaq    (%r14,%rax,8), %r9
    vmovsd    (%r9), %xmm0
    vaddsd   8(%r9), %xmm0, %xmm0
    vaddsd  16(%r9), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    leaq    (%rsi,%rax,8), %r10
    vmovsd  %xmm0, 8(%r10)
    incq    %rax
    decq    %rcx
    jne     .Lp2_scalar
.Lp2_done:

    decq    %r12
    jne     .Ltstep

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lret:
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
