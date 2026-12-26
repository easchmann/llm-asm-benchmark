    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # count of interior points = n - 2
    movq    %r13, %rbx
    subq    $2, %rbx            # rbx = count

    # broadcast 1/3
    vmovsd  .LC_third(%rip), %xmm15
    vbroadcastsd .LC_third(%rip), %ymm14

.Ltstep_loop:
    # ---- phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----
    movq    %r14, %rdi          # src = A
    movq    %r15, %rsi          # dst = B
    call_stencil_1:
    movq    %rbx, %rax          # remaining
    xorq    %rcx, %rcx          # index i-1 offset base (0)

    # vector part: process 4 at a time
    movq    %rax, %r8
    andq    $-4, %r8            # vector count (multiple of 4)
    testq   %r8, %r8
    je      .Lp1_tail_start

.Lp1_vec:
    vmovupd (%rdi,%rcx,8), %ymm0        # A[i-1..i+2]
    vmovupd 8(%rdi,%rcx,8), %ymm1       # A[i..i+3]
    vmovupd 16(%rdi,%rcx,8), %ymm2      # A[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rsi,%rcx,8)       # B[i..i+3]
    addq    $4, %rcx
    subq    $4, %r8
    jne     .Lp1_vec

.Lp1_tail_start:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lp1_end

.Lp1_tail:
    vmovsd  (%rdi,%rcx,8), %xmm0
    vaddsd  8(%rdi,%rcx,8), %xmm0, %xmm0
    vaddsd  16(%rdi,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%rcx,8)
    addq    $1, %rcx
    subq    $1, %rax
    jne     .Lp1_tail

.Lp1_end:

    # ---- phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----
    movq    %r15, %rdi          # src = B
    movq    %r14, %rsi          # dst = A
    movq    %rbx, %rax
    xorq    %rcx, %rcx

    movq    %rax, %r8
    andq    $-4, %r8
    testq   %r8, %r8
    je      .Lp2_tail_start

.Lp2_vec:
    vmovupd (%rdi,%rcx,8), %ymm0
    vmovupd 8(%rdi,%rcx,8), %ymm1
    vmovupd 16(%rdi,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rsi,%rcx,8)
    addq    $4, %rcx
    subq    $4, %r8
    jne     .Lp2_vec

.Lp2_tail_start:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lp2_end

.Lp2_tail:
    vmovsd  (%rdi,%rcx,8), %xmm0
    vaddsd  8(%rdi,%rcx,8), %xmm0, %xmm0
    vaddsd  16(%rdi,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%rcx,8)
    addq    $1, %rcx
    subq    $1, %rax
    jne     .Lp2_tail

.Lp2_end:

    subq    $1, %r12
    jne     .Ltstep_loop

    vzeroupper

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC_third:
    .double 0.33333333333333333333333333333333

    .section .note.GNU-stack,"",@progbits
