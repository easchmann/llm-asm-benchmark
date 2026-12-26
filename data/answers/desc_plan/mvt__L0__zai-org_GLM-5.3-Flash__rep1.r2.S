# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# Reference computation:
#   for i: for j: x1[i] += A[i*n + j] * y_1[j];
#   for i: for j: x2[i] += A[j*n + i] * y_2[j];
#
# Part 1 is kept in the reference loop order (i outer, j inner): A[i][j] is
# then walked contiguously, and x1[i] is accumulated in a register in
# exactly the reference add order (scalar path, no reassociation).
#
# Part 2 is reordered with j outer / i inner:
#   for j: for i: x2[i] += y_2[j] * A[j*n + i];
# For each x2[i] the additions still happen for j = 0..n-1 in order, so the
# per-element sum order (and mul-then-add rounding) is identical to the
# reference; A[.][i] is contiguous, which allows 4-wide AVX vectorization.
# No FMA is used: separate mul/add preserves the exact mul-then-add rounding.

    .text
    .globl  mvt
    .type   mvt, @function
    .align  16
mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

# Register usage:
#   r10 = n
#   r11 = byte row stride of A = 8*n
#   r14 = n & ~3 (vector limit in elements, used in part 2)
#   Part 1: rbx = i, r12 = A + 8*n*i (row base), rax = j
#   Part 2: rbx = j, r12 = A + 8*n*j (row base), r13 = i
#
    mov     %rdi, %r10           # n
    mov     %r10, %r11
    shl     $3, %r11             # r11 = 8*n bytes (stride between rows of A)
    mov     %r10, %r14
    and     $-4, %r14            # r14 = floor(n/4)*4

# ---------------- Part 1: x1[i] += A[i*n + j] * y_1[j] ----------------
# Reference loop order: i outer, j inner. A row is contiguous, y_1 is
# contiguous; x1[i] is kept in xmm1 and accumulated in exact order.
    xor     %ebx, %ebx           # i = 0
    mov     %r9, %r12            # r12 = A (row base for i = 0)
.Louter1:
    cmp     %r10, %rbx
    jge     .Lpart2
    vmovsd  (%rsi,%rbx,8), %xmm1          # acc = x1[i]
    xor     %eax, %eax                    # j = 0
.Linner1:
    cmp     %r10, %rax
    jge     .Lstore1
    vmovsd  (%r12,%rax,8), %xmm2          # A[i*n + j]
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2   # * y_1[j]
    vaddsd  %xmm2, %xmm1, %xmm1           # acc += product (mul-then-add)
    inc     %rax
    jmp     .Linner1
.Lstore1:
    vmovsd  %xmm1, (%rsi,%rbx,8)          # store x1[i]
    add     %r11, %r12                    # next row of A
    inc     %rbx
    jmp     .Louter1

# ---------------- Part 2: x2[i] += A[j*n + i] * y_2[j] ----------------
# Reordered: j outer, i inner. Per element x2[i] still accumulates the j
# terms in the order j = 0..n-1, so results are bit-exact vs. the reference.
.Lpart2:
    xor     %ebx, %ebx           # j = 0
    mov     %r9, %r12            # r12 = A (row base for j = 0)
.Louter2:
    cmp     %r10, %rbx
    jge     .Ldone
    vbroadcastsd (%r8,%rbx,8), %ymm3      # broadcast y_2[j]
    xor     %r13d, %r13d                  # i = 0
.Lvec2:
    cmp     %r14, %r13
    jge     .Ltail2
    vmulpd  (%r12,%r13,8), %ymm3, %ymm4   # ymm4 = y_2[j] * A[j*n+i .. +3]
    vaddpd  (%rdx,%r13,8), %ymm4, %ymm4   # += x2[i..i+3]
    vmovupd %ymm4, (%rdx,%r13,8)          # store x2[i..i+3]
    add     $4, %r13
    jmp     .Lvec2
.Ltail2:
    cmp     %r10, %r13
    jge     .Ladv2
    vmovsd  (%r8,%rbx,8), %xmm4           # y_2[j]
    vmulsd  (%r12,%r13,8), %xmm4, %xmm4   # * A[j*n + i]
    vaddsd  (%rdx,%r13,8), %xmm4, %xmm4   # + x2[i]
    vmovsd  %xmm4, (%rdx,%r13,8)          # store x2[i]
    inc     %r13
    jmp     .Ltail2
.Ladv2:
    add     %r11, %r12                    # next row of A (r12 += 8*n)
    inc     %rbx
    jmp     .Louter2

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt
