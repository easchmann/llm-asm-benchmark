# atax: y = A^T * (A * x)
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# A[i*n + j], x/y have n elements, tmp has m elements.
#
# Phase 1: tmp[i] = sum_j A[i][j] * x[j]          (row dot products)
# Phase 2: y[j]   = sum_i A[i][j] * tmp[i]        (implemented as
#          zero y, then y[j] += A[i][j]*tmp[i] per row: row-major friendly)
#
# Uses AVX/FMA with a scalar tail so any runtime m, n are handled.

    .text
    .globl atax
    .type  atax, @function
atax:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %rbx              # rbx = m
    mov    %rsi, %r12              # r12 = n
    mov    %rdx, %r13              # r13 = A
    mov    %rcx, %r14              # r14 = x
    mov    %r8,  %r15              # r15 = y
    mov    %r9,  %rbp              # rbp = tmp

    mov    %r12, %r11
    shl    $3,   %r11              # r11 = n*8 (row stride in bytes)

# ------------------------------------------------------------------
# Phase 1: tmp[i] = dot(A row i, x)
# ------------------------------------------------------------------
    mov    %r13, %rsi              # rsi = pointer to current row of A
    xor    %r10, %r10              # r10 = i

.L1_row:
    # zero accumulator
    vpxor  %xmm0, %xmm0, %xmm0

    # split length into vector part (multiple of 4) and scalar remainder
    mov    %r12, %rcx
    mov    %rcx, %rdx
    and    $3,   %rdx              # rdx = n % 4 (remainder count)
    and    $-4,  %rcx
    shl    $3,   %rcx              # rcx = vector part in bytes

    xor    %r8,  %r8               # r8 = byte offset within row

.L1_vec:
    cmp    %rcx, %r8
    jae    .L1_tail
    vmovupd (%r14,%r8), %ymm1      # x[j..j+3]
    vmovupd (%rsi,%r8), %ymm2      # A[i][j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0
    add    $32,  %r8
    jmp    .L1_vec

.L1_tail:
    mov    %rcx, %r9
    shr    $3,   %r9               # r9 = scalar start index j = n & ~3
.L1_scal:
    cmp    %r12, %r9
    jae    .L1_hsum
    movsd  (%r14,%r9,8), %xmm1
    movsd  (%rsi,%r9,8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r9
    jmp    .L1_scal

.L1_hsum:
    # horizontal sum of the 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # lane 0 = total
    vmovsd %xmm0, (%rbp,%r10,8)    # tmp[i] = result

    add    %r11, %rsi              # advance to next row of A
    inc    %r10
    cmp    %rbx, %r10
    jb     .L1_row

# ------------------------------------------------------------------
# Zero y (n doubles)
# ------------------------------------------------------------------
    vpxor  %xmm0, %xmm0, %xmm0
    mov    %r12, %rax
    shl    $3,   %rax              # rax = total bytes of y
    mov    %rax, %rcx
    and    $-32, %rcx              # rcx = vector bytes

    xor    %r8,  %r8
.Lz_vec:
    cmp    %rcx, %r8
    jae    .Lz_tail
    vmovupd %ymm0, (%r15,%r8)
    add    $32,  %r8
    jmp    .Lz_vec
.Lz_tail:
    cmp    %rax, %r8
    jae    .Lz_done
    movq   $0,   (%r15,%r8)
    add    $8,   %r8
    jmp    .Lz_tail
.Lz_done:

# ------------------------------------------------------------------
# Phase 2: for each row i: y[j] += A[i][j] * tmp[i]
# ------------------------------------------------------------------
    mov    %r13, %rsi              # rsi = pointer to current row of A
    xor    %r10, %r10              # r10 = i

.L2_row:
    vbroadcastsd (%rbp,%r10,8), %ymm3   # ymm3 = tmp[i] (AVX2)

    xor    %r8,  %r8               # r8 = byte offset within row
.L2_vec:
    cmp    %rcx, %r8
    jae    .L2_tail
    vmovupd (%r15,%r8), %ymm1      # y[j..j+3]
    vmovupd (%rsi,%r8), %ymm2      # A[i][j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1
    vmovupd %ymm1, (%r15,%r8)
    add    $32,  %r8
    jmp    .L2_vec

.L2_tail:
    mov    %rcx, %r9
    shr    $3,   %r9               # r9 = scalar start index j
.L2_scal:
    cmp    %r12, %r9
    jae    .L2_next
    movsd  (%r15,%r9,8), %xmm1     # y[j]
    movsd  (%rsi,%r9,8), %xmm2     # A[i][j]
    mulsd  %xmm3, %xmm2            # A[i][j] * tmp[i]
    addsd  %xmm2, %xmm1
    movsd  %xmm1, (%r15,%r9,8)
    inc    %r9
    jmp    .L2_scal

.L2_next:
    add    %r11, %rsi              # advance to next row of A
    inc    %r10
    cmp    %rbx, %r10
    jb     .L2_row

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
