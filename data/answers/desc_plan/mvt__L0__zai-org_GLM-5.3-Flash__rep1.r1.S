# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# Computes:
#   for i: for j: x1[i] += A[i*n + j] * y_1[j];
#   for i: for j: x2[i] += A[j*n + i] * y_2[j];
#
# Both parts are reordered with j as the outer loop and i as the inner loop,
# so that every pass over A walks contiguous memory (row A[j][*]):
#   for j: for i: x1[i] += y_1[j] * A[j*n + i];
#   for j: for i: x2[i] += y_2[j] * A[j*n + i];
# Accumulation order for each x1[i]/x2[i] (j = 0..n-1) is unchanged, and
# separate mul/add (no FMA) keeps the exact mul-then-add rounding.

    .text
    .globl  mvt
    .type   mvt, @function
    .align  16
mvt:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    sub     $8, %rsp             # keep rsp 16-byte aligned (5 pushes + 1 sub)

# Register usage:
#   r10 = n
#   r11 = byte row stride of A        = 8*n
#   r14 = n & ~3 (vector limit in elements)
#   rbx = j (outer counter)
#   r12 = A + 8*n*j  (current row base of A)
#   r13 = i (inner counter, elements)
#
    mov     %rdi, %r10           # n
    mov     %r10, %r11
    shl     $3, %r11             # r11 = 8*n  (byte stride between rows of A)
    mov     %r10, %r14
    and     $-4, %r14            # r14 = floor(n/4)*4

# ---------------- Part 1: x1[i] += y_1[j] * A[j*n + i] ----------------
    xor     %ebx, %ebx           # j = 0
    mov     %r9, %r12            # r12 = A
.Louter1:
    cmp     %r10, %rbx
    jge     .Lpart2
    vmovsd  (%rcx,%rbx,8), %xmm0          # y_1[j]
    vbroadcastsd %xmm0, %ymm0              # broadcast to all lanes
    xor     %r13d, %r13d         # i = 0
.Lvec1:
    cmp     %r14, %r13
    jge     .Ltail1
    vmulpd  (%r12,%r13,8), %ymm0, %ymm1   # ymm1 = y_1[j] * A[j*n+i .. +3]
    vaddpd  (%rsi,%r13,8), %ymm1, %ymm1   # += x1[i..i+3]
    vmovupd %ymm1, (%rsi,%r13,8)          # store x1[i..i+3]
    add     $4, %r13
    jmp     .Lvec1
.Ltail1:
    cmp     %r10, %r13
    jge     .Ladv1
    vmovsd  (%rcx,%rbx,8), %xmm1          # y_1[j]
    vmulsd  (%r12,%r13,8), %xmm1, %xmm1   # * A[j*n+i]
    vaddsd  (%rsi,%r13,8), %xmm1, %xmm1   # + x1[i]
    vmovsd  %xmm1, (%rsi,%r13,8)          # store x1[i]
    inc     %r13
    jmp     .Ltail1
.Ladv1:
    add     %r11, %r12           # next row of A  (r12 += 8*n)
    inc     %rbx
    jmp     .Louter1

# ---------------- Part 2: x2[i] += y_2[j] * A[j*n + i] ----------------
.Lpart2:
    xor     %ebx, %ebx           # j = 0
    mov     %r9, %r12            # r12 = A
.Louter2:
    cmp     %r10, %rbx
    jge     .Ldone
    vmovsd  (%r8,%rbx,8), %xmm3           # y_2[j]
    vbroadcastsd %xmm3, %ymm3             # broadcast to all lanes
    xor     %r13d, %r13d         # i = 0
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
    vmulsd  (%r12,%r13,8), %xmm4, %xmm4   # * A[j*n+i]
    vaddsd  (%rdx,%r13,8), %xmm4, %xmm4   # + x2[i]
    vmovsd  %xmm4, (%rdx,%r13,8)          # store x2[i]
    inc     %r13
    jmp     .Ltail2
.Ladv2:
    add     %r11, %r12           # next row of A  (r12 += 8*n)
    inc     %rbx
    jmp     .Louter2

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
