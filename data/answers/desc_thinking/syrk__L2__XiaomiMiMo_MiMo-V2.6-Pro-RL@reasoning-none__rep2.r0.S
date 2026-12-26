    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta
    movq    %rdx, %r14          # C
    movq    %rcx, %r15          # A

    vbroadcastsd %xmm8, %ymm0
    vbroadcastsd %xmm9, %ymm1

    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %rbx          # rbx = n*8

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r8           # r8 = m*8

    xorq    %r9, %r9            # i = 0

.Lrow:
    cmpq    %r12, %r9
    jge     .Lend

    movq    %r9, %rax
    imulq   %rbx, %rax
    leaq    (%r14,%rax),%r10    # &C[i,0]

    movq    %r9, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax),%r11    # &A[i,0]

    xorq    %rdi, %rdi          # j = 0

.Lcol:
    cmpq    %r9, %rdi
    jg      .Lrow_next

    movq    %rdi, %rax
    shlq    $3, %rax
    leaq    (%r10,%rax),%rsi    # &C[i,j]

    movq    %rdi, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax),%rdx    # &A[j,0]

    # accumulate dot product
    vpxor   %ymm4, %ymm4, %ymm4
    xorpd   %xmm5, %xmm5

    movq    %r13, %rcx          # k = m
    xorq    %rax, %rax          # byte offset

.Lvec:
    cmpq    $4, %rcx
    jl      .Lscalar

    vmovupd (%r11,%rax), %ymm2
    vmovupd (%rdx,%rax), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4

    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lvec

.Lscalar:
    testq   %rcx, %rcx
    jle     .Lreduce

    movsd   (%r11,%rax), %xmm2
    mulsd   (%rdx,%rax), %xmm2
    addsd   %xmm2, %xmm5

    addq    $8, %rax
    decq    %rcx
    jmp     .Lscalar

.Lreduce:
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm3
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm4        # xmm4 = sum

    mulsd   %xmm8, %xmm4        # * alpha

    movsd   (%rsi), %xmm2
    mulsd   %xmm9, %xmm2
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rsi)

    incq    %rdi
    jmp     .Lcol

.Lrow_next:
    incq    %r9
    jmp     .Lrow

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
