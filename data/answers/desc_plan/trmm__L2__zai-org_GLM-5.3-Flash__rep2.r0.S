# void trmm(long m, long n, double alpha, const double *A, double *B)
# Computes B = alpha * A^T * B, where A is m x m unit lower triangular
# and B is m x n, both row-major. B is overwritten in place.
#
# System V AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
# GNU assembler, AT&T syntax. Uses AVX/AVX2 (no AVX-512, no FMA).

    .text
    .globl trmm
    .p2align 4
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rsi, %rbx          # rbx = n
    mov %rdi, %r12          # r12 = m
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = B
    vmovsd %xmm0, %xmm8     # xmm8 = alpha (scalar)
    vbroadcastsd %xmm0, %ymm9   # ymm9 = alpha broadcast

    lea -1(%r12), %rsi      # rsi = i, runs m-1 down to 0

.Louter:
    # rbp = &B[i][0] = B + i * n * 8
    mov %rsi, %r9
    imul %rbx, %r9
    lea (%r14,%r9,8), %rbp

    # ---- Pass 1: scale row i of B by alpha ----
    # vector part: floor(n/4) iterations of 4 doubles
    mov %rbx, %rcx
    shr $2, %rcx
    mov %rbp, %r10
    je .Lscale_tail
.Lscale_vec:
    vmovupd (%r10), %ymm1
    vmulpd %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    add $32, %r10
    dec %rcx
    jne .Lscale_vec
.Lscale_tail:
    # scalar tail: n mod 4 elements
    mov %rbx, %rax
    and $3, %rax
    je .Lstart_k
.Lscale_st:
    vmovsd (%r10), %xmm1
    vmulsd %xmm8, %xmm1, %xmm1
    vmovsd %xmm1, (%r10)
    add $8, %r10
    dec %rax
    jne .Lscale_st

.Lstart_k:
    # ---- Pass 2: accumulate over k = i+1 .. m-1 ----
    # k-loop trip count = m - 1 - i
    mov %r12, %rdi
    dec %rdi
    sub %rsi, %rdi

    # r15 = &A(i+1, i) = A + (i+1)*m*8 + i*8
    lea 1(%rsi), %r9
    imul %r12, %r9
    lea (%r13,%r9,8), %r15
    lea (%r15,%rsi,8), %r15

    # r8 = &B[i+1][0] = rbp + n*8
    lea (%rbp,%rbx,8), %r8

    test %rdi, %rdi
    jz .Lnext_i
.Lkloop:
    # ymm4 = A(k, i) broadcast
    vbroadcastsd (%r15), %ymm4

    # vector j loop: floor(n/4) iterations
    mov %rbx, %rcx
    shr $2, %rcx
    mov %rbp, %r10          # &B[i][0]
    mov %r8,  %r11          # &B[k][0]
    je .Lacc_tail
.Lacc_vec:
    vmovupd (%r11), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vaddpd (%r10), %ymm1, %ymm1
    vmovupd %ymm1, (%r10)
    add $32, %r10
    add $32, %r11
    dec %rcx
    jne .Lacc_vec
.Lacc_tail:
    # scalar tail: n mod 4 elements
    mov %rbx, %rax
    and $3, %rax
    je .Lknext
.Lacc_st:
    vmovsd (%r11), %xmm1
    vmulsd %xmm4, %xmm1, %xmm1
    vaddsd (%r10), %xmm1, %xmm1
    vmovsd %xmm1, (%r10)
    add $8, %r10
    add $8, %r11
    dec %rax
    jne .Lacc_st
.Lknext:
    lea (%r15,%r12,8), %r15     # advance to A(k+1, i): step m*8
    lea (%r8,%rbx,8),  %r8      # advance to &B[k+1][0]: step n*8
    dec %rdi
    jne .Lkloop

.Lnext_i:
    dec %rsi
    jns .Louter

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size trmm, .-trmm
