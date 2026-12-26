# double dot(long n, const double *x, const double *y)
# Computes the dot product using AVX: 4 doubles per iteration with a
# vector accumulator, then a scalar loop for the remainder.

    .section .text
    .globl  dot
    .type   dot, @function

# System V AMD64:
#   rdi = n
#   rsi = x
#   rdx = y
# Result returned in xmm0 (low double).

dot:
    mov     %rdi, %r8              # copy of n
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator = {0,0,0,0}

    mov     %rdi, %rax
    shr     $2, %rax               # number of 4-element blocks
    test    %rax, %rax
    je      .Ltail                 # n < 4: skip vector loop

    .p2align 4
.Lvec_loop:
    vmovupd (%rsi), %ymm1          # load 4 doubles from x (unaligned OK)
    vmulpd  (%rdx), %ymm1, %ymm1   # x[4i..4i+3] * y[4i..4i+3]
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add     $32, %rsi
    add     $32, %rdx
    dec     %rax
    jne     .Lvec_loop

.Ltail:
    and     $3, %r8                # remaining elements (n mod 4)
    je      .Ldone                 # no remainder

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1          # load one double from x
    vmulsd  (%rdx), %xmm1, %xmm1   # multiply by corresponding element of y
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate in low element of xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jne     .Lscalar_loop

.Ldone:
    # Horizontal sum: reduce ymm0 -> xmm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1  # upper two doubles
    vaddpd  %xmm1, %xmm0, %xmm0    # pairwise add
    vunpckhpd %xmm0, %xmm0, %xmm1  # move high double to low
    vaddsd  %xmm1, %xmm0, %xmm0    # final scalar sum in xmm0

    vzeroupper                     # avoid AVX-SSE transition penalty
    ret

    .size dot, .-dot
