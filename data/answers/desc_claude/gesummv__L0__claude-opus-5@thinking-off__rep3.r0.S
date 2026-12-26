    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = B
# rcx = tmp
# r8  = x
# r9  = y

gesummv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10          # n
    movq    %rsi, %r11          # A
    movq    %rdx, %rbx          # B
    movq    %r8,  %r12          # x
    movq    %r9,  %r13          # y

    # broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm14  # not needed as vector, but keep scalars
    vmovsd  %xmm0, %xmm0, %xmm12 # alpha
    vmovsd  %xmm1, %xmm1, %xmm13 # beta

    movq    %r10, %r14
    shlq    $3, %r14            # row stride in bytes = n*8

    xorq    %rbp, %rbp          # i = 0

.Lrow_loop:
    # row pointers
    movq    %rbp, %rax
    imulq   %r14, %rax          # i * n * 8
    leaq    (%r11,%rax), %rsi   # &A[i*n]
    leaq    (%rbx,%rax), %rdx   # &B[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0 # acc tmp (vector)
    vxorpd  %ymm1, %ymm1, %ymm1 # acc y   (vector)
    vxorpd  %ymm2, %ymm2, %ymm2 # acc tmp2
    vxorpd  %ymm3, %ymm3, %ymm3 # acc y2

    xorq    %rax, %rax          # j = 0

    movq    %r10, %r15
    andq    $-8, %r15           # n8 = n & ~7
    cmpq    $0, %r15
    je      .Lvec4_check

.Lvec8_loop:
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd (%rdx,%rax,8), %ymm6
    vmovupd 32(%rdx,%rax,8), %ymm7
    vmovupd (%r12,%rax,8), %ymm8
    vmovupd 32(%r12,%rax,8), %ymm9

    vmulpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm9, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm9, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $8, %rax
    cmpq    %r15, %rax
    jb      .Lvec8_loop

.Lvec4_check:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    movq    %r10, %r15
    andq    $-4, %r15
    cmpq    %r15, %rax
    jae     .Lhoriz

.Lvec4_loop:
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd (%rdx,%rax,8), %ymm6
    vmovupd (%r12,%rax,8), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lvec4_loop

.Lhoriz:
    # horizontal sum ymm0 -> xmm10 (tmp), ymm1 -> xmm11 (y)
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm10

    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm11

    # scalar tail
    cmpq    %r10, %rax
    jae     .Lrow_end

.Ltail_loop:
    vmovsd  (%r12,%rax,8), %xmm8
    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  %xmm8, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  (%rdx,%rax,8), %xmm6
    vmulsd  %xmm8, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm11, %xmm11
    incq    %rax
    cmpq    %r10, %rax
    jb      .Ltail_loop

.Lrow_end:
    # store tmp[i] (scratch, but harmless)
    vmovsd  %xmm10, (%rcx,%rbp,8)
    vmulsd  %xmm12, %xmm10, %xmm10
    vmulsd  %xmm13, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r13,%rbp,8)

    incq    %rbp
    cmpq    %r10, %rbp
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
