# double dot(long n, const double *x, const double *y)
# Computes sum over i of x[i]*y[i].
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.

    .text
    .globl dot
    .type  dot, @function
dot:
    # Zero the vector accumulator (ymm4, low lane doubles as scalar accumulator)
    vxorpd  %ymm4, %ymm4, %ymm4

    # Number of full 4-double blocks
    mov     %rdi, %rcx
    shr     $2, %rcx
    test    %rcx, %rcx
    je      .Ltail

.Lloop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lloop

.Ltail:
    # Handle remainder (n mod 4) elements with scalar ops
    mov     %rdi, %rax
    and     $3, %rax
    test    %rax, %rax
    je      .Lreduce

.Lscalar:
    vmovsd  (%rsi), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jne     .Lscalar

.Lreduce:
    # Horizontal sum of the 4 lanes of ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0     # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 lane 0 = total sum
    ret

    .size dot, .-dot
