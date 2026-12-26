    .text
    .globl jacobi1d
    .type jacobi1d, @function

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

    # number of interior points: m = n - 2
    movq    %rsi, %r8
    subq    $2, %r8
    jle     .Ldone                  # n <= 2 -> nothing to do (n>=3 guaranteed)

    movq    %rdi, %r9               # t counter
    movq    %rdx, %r10              # A
    movq    %rcx, %r11              # B

    # one-third constant broadcast
    vbroadcastsd .Lthird(%rip), %ymm15

    # vector trip count: vm = m & ~3  (number of elements done by AVX)
    movq    %r8, %r12
    andq    $-4, %r12               # r12 = vectorized count

.Ltloop:
    # ---------------- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------------
    xorq    %rax, %rax              # k = 0  (element index offset within interior)
    testq   %r12, %r12
    je      .Lp1_tail

.Lp1_vec:
    # interior element index i = k+1 ; address A + 8*(k+1)
    leaq    (%r10,%rax,8), %rbx     # &A[k]       == &A[i-1]
    vmovupd (%rbx), %ymm0           # A[i-1..i+2]
    vmovupd 8(%rbx), %ymm1          # A[i  ..i+3]
    vmovupd 16(%rbx), %ymm2         # A[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    leaq    (%r11,%rax,8), %rbx
    vmovupd %ymm0, 8(%rbx)          # &B[k+1]
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lp1_vec

.Lp1_tail:
    cmpq    %r8, %rax
    jae     .Lpass2
.Lp1_s:
    leaq    (%r10,%rax,8), %rbx
    vmovsd  (%rbx), %xmm0           # A[k]   = A[i-1]
    vaddsd  8(%rbx), %xmm0, %xmm0   # A[i]
    vaddsd  16(%rbx), %xmm0, %xmm0  # A[i+1]
    vmulsd  %xmm15, %xmm0, %xmm0
    leaq    (%r11,%rax,8), %rbx
    vmovsd  %xmm0, 8(%rbx)
    addq    $1, %rax
    cmpq    %r8, %rax
    jb      .Lp1_s

.Lpass2:
    # ---------------- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------------
    xorq    %rax, %rax
    testq   %r12, %r12
    je      .Lp2_tail

.Lp2_vec:
    leaq    (%r11,%rax,8), %rbx
    vmovupd (%rbx), %ymm0
    vmovupd 8(%rbx), %ymm1
    vmovupd 16(%rbx), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    leaq    (%r10,%rax,8), %rbx
    vmovupd %ymm0, 8(%rbx)
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lp2_vec

.Lp2_tail:
    cmpq    %r8, %rax
    jae     .Lnext_t
.Lp2_s:
    leaq    (%r11,%rax,8), %rbx
    vmovsd  (%rbx), %xmm0
    vaddsd  8(%rbx), %xmm0, %xmm0
    vaddsd  16(%rbx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    leaq    (%r10,%rax,8), %rbx
    vmovsd  %xmm0, 8(%rbx)
    addq    $1, %rax
    cmpq    %r8, %rax
    jb      .Lp2_s

.Lnext_t:
    subq    $1, %r9
    jne     .Ltloop

    vzeroupper

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .quad   0x3FD5555555555555      # 1.0/3.0 (nearest double)
