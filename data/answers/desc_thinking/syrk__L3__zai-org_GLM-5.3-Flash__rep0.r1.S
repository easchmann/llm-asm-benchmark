# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64 arguments:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Computes  C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
# for all j <= i (lower triangle including the diagonal); upper triangle untouched.
#
# C: n x n row-major, A: n x m row-major (doubles).
# GNU assembler, AT&T syntax, x86-64 Linux, uses AVX only (no AVX-512, no FMA).

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx              # rbx = n
    mov  %rsi, %rbp              # rbp = m
    mov  %rdx, %r12              # r12 = C (base)
    mov  %rcx, %r13              # r13 = A (base)

    xor  %r14, %r14              # i = 0
.Lrow:
    cmp  %rbx, %r14
    jge  .Ldone

    # rsi = A row i base (element stride 1) = A + 8*i*m
    mov  %r14, %rax
    imul %rbp, %rax
    lea  (%r13,%rax,8), %rsi

    # r10 = C row i base = C + 8*i*n
    mov  %r14, %rax
    imul %rbx, %rax
    lea  (%r12,%rax,8), %r10

    xor  %r15, %r15              # j = 0
.Lcol:
    cmp  %r14, %r15
    jg   .Lcolend                # only j <= i

    # r11 = A row j base = A + 8*j*m
    mov  %r15, %rax
    imul %rbp, %rax
    lea  (%r13,%rax,8), %r11

    mov  %rsi, %r9               # r9 = walk pointer through A row i

    # ---------------- dot product: sum_k A[i][k]*A[j][k] ----------------
    vxorpd %ymm2, %ymm2, %ymm2   # vector accumulator (4 doubles)
    mov  %rbp, %rcx
    shr  $2, %rcx                # number of full 4-double blocks
.Lkvec:
    test %rcx, %rcx
    jz   .Lktail
    vmovupd (%r9),  %ymm3
    vmovupd (%r11), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3   # ymm3 = row_i * row_j (per-lane)
    vaddpd %ymm3, %ymm2, %ymm2
    add  $32, %r9
    add  $32, %r11
    dec  %rcx
    jnz  .Lkvec

.Lktail:
    vxorpd %xmm5, %xmm5, %xmm5   # scalar accumulator for remainder
    mov  %rbp, %rcx
    and  $3, %rcx                # m mod 4
    jz   .Lkcombine
.Lkscal:
    vmovsd (%r9),  %xmm3
    vmovsd (%r11), %xmm4
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5
    add  $8, %r9
    add  $8, %r11
    dec  %rcx
    jnz  .Lkscal

.Lkcombine:
    # horizontal sum of the 4 vector lanes
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2   # [a0+a2, a1+a3]
    vhaddpd %xmm2, %xmm2, %xmm2  # both lanes = full sum
    # add scalar tail contribution
    vaddsd %xmm5, %xmm2, %xmm2
    # multiply by alpha
    vmulsd %xmm0, %xmm2, %xmm2

    # ---------------- C[i][j] = alpha*A_i.A_j + beta*C[i][j] ----------------
    vmovsd (%r10,%r15,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3   # beta * C[i][j]
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%r15,8)  # store (lower triangle only)

    inc  %r15
    jmp  .Lcol

.Lcolend:
    inc  %r14
    jmp  .Lrow

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size syrk, .-syrk
