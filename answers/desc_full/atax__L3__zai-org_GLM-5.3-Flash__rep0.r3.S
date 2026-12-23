# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   y = A^T * (A * x)
#   A is m x n row-major, x has n elements, y output, tmp scratch.
# AVX / AVX2, System V ABI, GNU assembler (AT&T syntax).
#
# Register usage:
#   rdi = m (kept for row-index computation)
#   rbx = n
#   r10 = row counter (rows remaining)
#   r11 = pointer to current row of A
#   r12 = pointer to x
#   r13 = pointer to y (base)
#   r14 = pointer to tmp
#   r15 = pointer to A (base)
#   r9  = running pointer into tmp
#   rbp = running pointer into x / y
#   rax = element counter for inner loops
#   ymm3 = vector accumulator, ymm4 = vector of x[j..j+3] / broadcast tmp[i],
#   xmm4 = scalar tail accumulator, xmm6 = scalar x[j] for the tail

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
    # rdi = m (row count)

# ------------------------------------------------------------------ #
# Zero y[0..n), since its initial contents are undefined              #
# ------------------------------------------------------------------ #
    mov     %rbx, %rax
    mov     %r13, %rbp
    vxorpd  %ymm0, %ymm0, %ymm0
.zloop:
    cmp     $4, %rax
    jl      .ztail
    vmovupd %ymm0, (%rbp)
    add     $32, %rbp
    sub     $4, %rax
    jmp     .zloop
.ztail:
    test    %rax, %rax
    jz      .zdone
.zs:
    vmovsd  %xmm0, (%rbp)
    add     $8, %rbp
    dec     %rax
    jnz     .zs
.zdone:

# ------------------------------------------------------------------ #
# Phase 1: tmp[i] = sum_j A[i][j] * x[j]                              #
# ------------------------------------------------------------------ #
    mov     %rdi, %r10              # r10 = rows remaining (m)
    mov     %r15, %r11              # r11 -> A[0][0]
.p1row:
    vxorpd  %ymm3, %ymm3, %ymm3    # vector accumulator (4 lanes)
    vxorpd  %xmm4, %xmm4, %xmm4    # scalar accumulator for the tail
    mov     %rbx, %rax              # rax = elements remaining in row
    mov     %r12, %rbp              # rbp -> x[j]

.p1vec:
    cmp     $4, %rax
    jl      .p1scal
    vmovupd (%rbp), %ymm4          # ymm4 = { x[j], x[j+1], x[j+2], x[j+3] }
    vmulpd  (%r11), %ymm4, %ymm5   # lane-wise A[i][j+k] * x[j+k]
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $32, %r11
    add     $32, %rbp
    sub     $4, %rax
    jmp     .p1vec

.p1scal:
    test    %rax, %rax
    jz      .p1done
.p1sd:
    vmovsd  (%rbp), %xmm6          # xmm6 = x[j]
    vmulsd  (%r11), %xmm6, %xmm5   # xmm5 = A[i][j] * x[j]
    vaddsd  %xmm5, %xmm4, %xmm4    # accumulate
    add     $8, %r11
    add     $8, %rbp
    dec     %rax
    jnz     .p1sd

.p1done:
    # horizontal reduction of ymm3 (sum of 4 lanes)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vpermilpd $1, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    # add the scalar-tail accumulator
    vaddsd  %xmm4, %xmm5, %xmm5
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
    vbroadcastsd (%r9), %ymm4      # ymm4 = tmp[i] in all lanes
    mov     %rbx, %rax              # rax = elements remaining in row
    mov     %r13, %rbp              # rbp -> y[j]

.p2loop:
    cmp     $4, %rax
    jl      .p2tail
    vmulpd  (%r11), %ymm4, %ymm5
    vmovupd (%rbp), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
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
    vmovsd  (%rbp), %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rbp)
    add     $8, %r11
    add     $8, %rbp
    dec     %rax
    jnz     .p2sd

.p2next:
    add     $8, %r9
    dec     %r10
    jnz     .p2row

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size atax, .-atax
