# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   y = A^T * (A * x)
#   A is m x n row-major, x has n elements, y/t tmp as described.
# AVX / AVX2 / FMA, System V ABI.

    .text
    .globl  atax
    .type   atax, @function
atax:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %rbx              # rbx = n
    mov     %rdx, %r15              # r15 = A
    mov     %rcx, %r12              # r12 = x
    mov     %r8,  %r13              # r13 = y
    mov     %r9,  %r14              # r14 = tmp
    # rdi = m (row counter), r11 = running row pointer into A

# ------------------------------------------------------------------ #
# Phase 1: tmp[i] = sum_j A[i][j] * x[j]                              #
# ------------------------------------------------------------------ #
    mov     %rdi, %r10              # r10 = rows remaining (m)
    mov     %r15, %r11              # r11 -> A[0][0]
.p1row:
    vxorpd  %ymm3, %ymm3, %ymm3    # vector accumulator
    vxorpd  %xmm4, %xmm4, %xmm4    # scalar (tail) accumulator
    mov     %rbx, %rax              # rax = elements remaining in row
    mov     %r12, %rbp              # rbp -> x[j]

.p1vec:
    cmp     $4, %rax
    jl      .p1scal
    vbroadcastsd 0(%r9), %ymm4     # clobber xmm4/ymm4 dummy: zeroed below is ok? no
    jmp     .p1vec_go
.p1vec_go:
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $32, %r11
    add     $32, %rbp
    sub     $4, %rax
    jmp     .p1vec

.p1scal:
    test    %rax, %rax
    jz      .p1done
.p1sd:
    vmulsd  (%r11), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    add     $8, %r11
    add     $8, %rbp
    dec     %rax
    jnz     .p1sd

.p1done:
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vpermilpd $1, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    # index of current row: i = m - r10
    mov     %r10, %rax
    neg     %rax
    add     %rdi, %rax
    vmovsd  %xmm5, (%r14,%rax,8)
    dec     %r10
    jnz     .p1row

# ------------------------------------------------------------------ #
# Phase 2: y[j] = sum_i tmp[i] * A[i][j]                              #
#   Implemented as y[:] += tmp[i] * A[i][:] for each row i, which     #
#   keeps the inner loop fully vectorizable over contiguous j.        #
# ------------------------------------------------------------------ #
    mov     %rdi, %r10              # r10 = rows remaining
    mov     %r15, %r11              # r11 -> A[0][0]
    mov     %r14, %r9               # r9 -> tmp[0]
.p2row:
    vbroadcastsd 0(%r9), %ymm4      # ymm4 = tmp[i]
    mov     %rbx, %rax              # rax = elements remaining in row
    mov     %r13, %rbp              # rbp -> y[j]

.p2loop:
    cmp     $4, %rax
    jl      .p2tail
    vmulpd  (%r11), %ymm4, %ymm5
    vaddpd  %ymm5, (%rbp), %ymm6
    vmovupd %ymm6, (%rbp)
    add     $32, %r11
    add     $32, %rbp
    sub     $4, %rax
    jmp     .p2loop

.p2tail:
    test    %rax, %rax
    jz      .p2next
.p2sd:
    vmulsd  (%r11), %xmm4, %xmm5
    vaddsd  %xmm5, (%rbp), %xmm6
    vmovsd  %xmm6, (%rbp)
    add     $8, %r11
    add     $8, %rbp
    dec     %rax
    jnz     .p2sd

.p2next:
    add     $8, %r9
    dec     %r10
    jnz     .p2row

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size atax, .-atax
