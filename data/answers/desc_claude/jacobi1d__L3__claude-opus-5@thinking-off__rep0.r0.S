    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# for t in 0 .. tsteps-1:
#     for i in 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#     for i in 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret
    cmpq    $3, %rsi
    jl      .Lret

    movq    %rsi, %r8
    subq    $2, %r8                 # r8 = m = number of interior elements (>=1)

    movq    %rdi, %r9               # r9 = remaining timesteps
    movq    %rdx, %r10              # r10 = A
    movq    %rcx, %r11              # r11 = B

    movq    %r8, %rsi
    andq    $-8, %rsi                # rsi = m rounded down to multiple of 8

    vbroadcastsd .Lthree(%rip), %ymm7   # 3.0 in all lanes

.Ltime_loop:
# ======================= phase 1: B <- stencil(A) =======================
    xorl    %eax, %eax              # j = 0  (interior index; i = j+1)
    testq   %rsi, %rsi
    je      .Ltail1

.Lvec1:
    vmovupd  (%r10,%rax,8), %ymm0       # A[i-1 ...]
    vmovupd 8(%r10,%rax,8), %ymm1       # A[i   ...]
    vmovupd 16(%r10,%rax,8), %ymm2      # A[i+1 ...]
    vmovupd 32(%r10,%rax,8), %ymm3
    vmovupd 40(%r10,%rax,8), %ymm4
    vmovupd 48(%r10,%rax,8), %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm3, %ymm3
    vdivpd  %ymm7, %ymm0, %ymm0
    vdivpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm0, 8(%r11,%rax,8)       # B[i ...]
    vmovupd %ymm3, 40(%r11,%rax,8)
    addq    $8, %rax
    cmpq    %rsi, %rax
    jb      .Lvec1

.Ltail1:
    cmpq    %r8, %rax
    jae     .Lphase2
.Lsca1:
    vmovsd   (%r10,%rax,8), %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  16(%r10,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r11,%rax,8)
    addq    $1, %rax
    cmpq    %r8, %rax
    jb      .Lsca1

# ======================= phase 2: A <- stencil(B) =======================
.Lphase2:
    xorl    %eax, %eax
    testq   %rsi, %rsi
    je      .Ltail2

.Lvec2:
    vmovupd  (%r11,%rax,8), %ymm0       # B[i-1 ...]
    vmovupd 8(%r11,%rax,8), %ymm1
    vmovupd 16(%r11,%rax,8), %ymm2
    vmovupd 32(%r11,%rax,8), %ymm3
    vmovupd 40(%r11,%rax,8), %ymm4
    vmovupd 48(%r11,%rax,8), %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm3, %ymm3
    vdivpd  %ymm7, %ymm0, %ymm0
    vdivpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm0, 8(%r10,%rax,8)       # A[i ...]
    vmovupd %ymm3, 40(%r10,%rax,8)
    addq    $8, %rax
    cmpq    %rsi, %rax
    jb      .Lvec2

.Ltail2:
    cmpq    %r8, %rax
    jae     .Lnext_t
.Lsca2:
    vmovsd   (%r11,%rax,8), %xmm0
    vaddsd  8(%r11,%rax,8), %xmm0, %xmm0
    vaddsd  16(%r11,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r10,%rax,8)
    addq    $1, %rax
    cmpq    %r8, %rax
    jb      .Lsca2

.Lnext_t:
    decq    %r9
    jne     .Ltime_loop

    vzeroupper
.Lret:
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .quad   0x4008000000000000      # 3.0

    .section .note.GNU-stack,"",@progbits
