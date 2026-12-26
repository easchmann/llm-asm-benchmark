# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx
    pushq   %r12

    leaq    -7(%rsi), %rbx              # loop limit for 8-wide steps (j < n-7)
    leaq    -3(%rsi), %r12              # loop limit for 4-wide steps (j < n-3)

    # y[j] = 0.0 for all j
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lzero

    movq    %rdx, %r10                  # r10 = pointer to current row of A
    xorl    %r11d, %r11d                # r11 = i

.Lrow:
    # tmp[i] = dot(A[i,:], x)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax

.Ldot8:
    cmpq    %rbx, %rax
    jge     .Ldot4
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r10,%rax,8), %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    jmp     .Ldot8

.Ldot4:
    cmpq    %r12, %rax
    jge     .Lhsum
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax

.Lhsum:
    vaddpd       %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vunpckhpd    %xmm0, %xmm0, %xmm1
    vaddsd       %xmm1, %xmm0, %xmm0

.Ldots:
    cmpq    %rsi, %rax
    jge     .Ldotdone
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldots

.Ldotdone:
    vmovsd       %xmm0, (%r9,%r11,8)    # tmp[i]
    vbroadcastsd %xmm0, %ymm2           # broadcast tmp[i]

    # y[j] += A[i,j] * tmp[i]
    xorl    %eax, %eax
.Ly4:
    cmpq    %r12, %rax
    jge     .Lys
    vmulpd  (%r10,%rax,8), %ymm2, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Ly4

.Lys:
    cmpq    %rsi, %rax
    jge     .Lnext
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    jmp     .Lys

.Lnext:
    leaq    (%r10,%rsi,8), %r10         # next row
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
