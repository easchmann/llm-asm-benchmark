    .section .rodata
    .align 32
one_third:
    .double 0.333333333333333333

    .section .text
    .globl jacobi1d
    .type jacobi1d,@function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    testq   %r12, %r12
    jle     .Lend

    movq    %r13, %rbp
    subq    $2, %rbp        # rbp = count = n-2 (number of interior elements)
    movq    %rbp, %rbx
    andq    $-4, %rbx       # rbx = vec_count (multiple of 4, <= count)

    vbroadcastsd one_third(%rip), %ymm0

.Ltstep:
    testq   %r12, %r12
    jz      .Lend

    # ---------------- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ----------------
    xorq    %rsi, %rsi
.Lp1v:
    cmpq    %rbx, %rsi
    jge     .Lp1r
    leaq    (%r14,%rsi,8), %rdi
    vmovupd (%rdi), %ymm1
    vmovupd 8(%rdi), %ymm2
    vmovupd 16(%rdi), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    leaq    8(%r15,%rsi,8), %rdi
    vmovupd %ymm1, (%rdi)
    addq    $4, %rsi
    jmp     .Lp1v
.Lp1r:
    cmpq    %rbp, %rsi
    jge     .Lp1done
    leaq    (%r14,%rsi,8), %rdi
    vmovsd  (%rdi), %xmm1
    vaddsd  8(%rdi), %xmm1, %xmm1
    vaddsd  16(%rdi), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    leaq    8(%r15,%rsi,8), %rdi
    vmovsd  %xmm1, (%rdi)
    incq    %rsi
    jmp     .Lp1r
.Lp1done:

    # ---------------- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ----------------
    xorq    %rsi, %rsi
.Lp2v:
    cmpq    %rbx, %rsi
    jge     .Lp2r
    leaq    (%r15,%rsi,8), %rdi
    vmovupd (%rdi), %ymm1
    vmovupd 8(%rdi), %ymm2
    vmovupd 16(%rdi), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    leaq    8(%r14,%rsi,8), %rdi
    vmovupd %ymm1, (%rdi)
    addq    $4, %rsi
    jmp     .Lp2v
.Lp2r:
    cmpq    %rbp, %rsi
    jge     .Lp2done
    leaq    (%r15,%rsi,8), %rdi
    vmovsd  (%rdi), %xmm1
    vaddsd  8(%rdi), %xmm1, %xmm1
    vaddsd  16(%rdi), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    leaq    8(%r14,%rsi,8), %rdi
    vmovsd  %xmm1, (%rdi)
    incq    %rsi
    jmp     .Lp2r
.Lp2done:

    decq    %r12
    jmp     .Ltstep

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d
