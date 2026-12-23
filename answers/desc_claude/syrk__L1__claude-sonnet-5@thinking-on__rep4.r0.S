# syrk.S
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# For i in [0, n), for j in [0, i]:
#   C[i*n+j] = beta*C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k]*A[j*m+k]

    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # m
    movq    %rdx, %r10         # C
    movq    %rcx, %r11         # A
    vmovapd %xmm0, %xmm8       # alpha (kept throughout)
    vmovapd %xmm1, %xmm9       # beta  (kept throughout)

    xorq    %r12, %r12         # i = 0
.Louter:
    cmpq    %r8, %r12
    jge     .Ldone

    # rowA_i = A + i*m
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13

    # rowC_i = C + i*n
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %r14

    xorq    %r15, %r15         # j = 0
.Linner:
    cmpq    %r12, %r15         # j - i
    jg      .Linner_done       # if j > i, done with this row

    # rowA_j = A + j*m
    movq    %r15, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %rbx

    xorq    %rcx, %rcx         # k = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator

    movq    %r9, %rdx
    andq    $-4, %rdx          # limit = m rounded down to multiple of 4

.Lvec_loop:
    cmpq    %rdx, %rcx
    jge     .Lvec_done
    vmovupd (%r13,%rcx,8), %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvec_loop
.Lvec_done:

    # horizontal sum of 4 doubles in ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lrem_loop:
    cmpq    %r9, %rcx
    jge     .Lrem_done
    vmovsd  (%r13,%rcx,8), %xmm1
    vmovsd  (%rbx,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lrem_loop
.Lrem_done:

    # C[i][j] = beta*C[i][j] + alpha*dot
    leaq    (%r14,%r15,8), %rax
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2    # beta * c
    vmulsd  %xmm8, %xmm0, %xmm0    # alpha * dot
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    incq    %r15
    jmp     .Linner

.Linner_done:
    incq    %r12
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
