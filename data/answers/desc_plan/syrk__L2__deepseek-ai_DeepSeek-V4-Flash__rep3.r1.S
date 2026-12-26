    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movsd   %xmm0, 0(%rsp)      # save alpha
    movsd   %xmm1, 8(%rsp)      # save beta

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # C
    movq    %rcx, %r15          # A

    xorq    %rbx, %rbx          # i = 0
.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # r10 = &A[i][0]
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r10

    xorq    %r8, %r8            # j = 0
.Lj_loop:
    cmpq    %rbx, %r8
    jg      .Lnext_i

    # rdx = &C[i][j]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    leaq    (%r14,%rax,8), %rdx

    # r11 = &A[j][0]
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r11

    # Accumulator = 0
    vxorps  %ymm7, %ymm7, %ymm7

    # k-loop: vector part processes 4 doubles at a time
    xorq    %rcx, %rcx          # k = 0
    movq    %r13, %r9
    andq    $-4, %r9            # r9 = m & ~3

.Lvec:
    cmpq    %r9, %rcx
    jge     .Lscalar

    vmovupd (%r10,%rcx,8), %ymm2    # A[i][k..k+3]
    vmovupd (%r11,%rcx,8), %ymm3    # A[j][k..k+3]
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm7, %ymm7

    addq    $4, %rcx
    jmp     .Lvec

.Lscalar:
    cmpq    %r13, %rcx
    jge     .Lhoriz

    movsd   (%r10,%rcx,8), %xmm2
    movsd   (%r11,%rcx,8), %xmm3
    mulsd   %xmm3, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7

    addq    $1, %rcx
    jmp     .Lscalar

.Lhoriz:
    # Horizontal sum of ymm7 into xmm7 (low 64 bits = total sum)
    vextractf128 $1, %ymm7, %xmm4
    vaddpd  %xmm4, %xmm7, %xmm7
    vpermilpd $1, %xmm7, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7

    # Load alpha and beta
    movsd   0(%rsp), %xmm4      # alpha
    movsd   8(%rsp), %xmm5      # beta

    # alpha * sum
    mulsd   %xmm7, %xmm4

    # beta * C[i][j]
    movsd   (%rdx), %xmm6
    mulsd   %xmm6, %xmm5

    # alpha*sum + beta*C[i][j] -> store back
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%rdx)

    addq    $1, %r8
    jmp     .Lj_loop

.Lnext_i:
    addq    $1, %rbx
    jmp     .Li_loop

.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
