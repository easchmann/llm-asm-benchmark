# double dot(long n, const double *x, const double *y)
# Computes s = sum_{i=0}^{n-1} x[i]*y[i]
# GNU assembler, AT&T syntax, System V AMD64 ABI
# n (rdi), x (rsi), y (rdx); result in xmm0

    .text
    .globl dot
    .type  dot, @function
    .p2align 4
dot:
    # accumulator = 0 (zeroes full ymm0 via AVX invariant)
    vxorpd  %xmm0, %xmm0, %xmm0

    # number of complete 4-double (32-byte) chunks
    mov     %rdi, %rax
    and     $-4, %rax
    je      .Lrem

.Lvec:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2      # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm2, %ymm0, %ymm0      # accumulate
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rax
    jne     .Lvec

.Lrem:
    # handle remaining 0..3 elements scalar
    mov     %rdi, %rax
    and     $3, %rax
    je      .Ldone
.Lreml:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jne     .Lreml

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
