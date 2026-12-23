# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   for i: x1[i] += sum_j A[i*n+j] * y_1[j];   (row access, contiguous)
#   for i: x2[i] += sum_j A[j*n+i] * y_2[j];   (column access in the source)
#
# Part 1 is done with a scalar, strictly sequential accumulation because
# the result must match the reference rounding order term-by-term.
# Part 2 is restructured so that j is the outer loop: each outer step is a
# contiguous row-saxpy x2[:] += A[j][:] * y_2[j].  For every element x2[i]
# the accumulation order over j is unchanged, and each step performs one
# rounded multiply followed by one rounded add, so it is bit-exact as well.

    .text
    .globl  mvt
    .type   mvt, @function

# Register map (System V AMD64):
#   n   -> rdi  (saved in %rbx)
#   x1  -> rsi
#   x2  -> rdx  (saved in %r14)
#   y_1 -> rcx
#   y_2 -> r8
#   A   -> r9
#   r10 = outer loop index, r11 = inner loop index,
#   r12/r15 = row pointers, rax = scratch, xmm0/xmm1/ymm1/ymm2/ymm3 = data

mvt:
    push    %rbx
    push    %r12
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = n
    mov     %rdx, %r14              # r14 = x2 base (part 2)

# ------------------------------------------------------------------ part 1
# x1[i] += dot(A row i, y_1), strictly sequential order (no reassociation)
    xor     %r10d, %r10d            # i = 0
.Louter1:
    mov     %r10, %r12
    imul    %rbx, %r12              # r12 = i * n
    lea     (%r9,%r12,8), %r12      # r12 = &A[i*n]
    vmovsd  (%rsi,%r10,8), %xmm0    # acc = x1[i]
    xor     %r11d, %r11d            # j = 0
.Linner1:
    vmovsd  (%r12,%r11,8), %xmm1    # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1   # A[i][j] * y_1[j]   (rounded)
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += product            (rounded)
    inc     %r11
    cmp     %r11, %rbx
    jne     .Linner1
    vmovsd  %xmm0, (%rsi,%r10,8)    # x1[i] = acc
    inc     %r10
    cmp     %r10, %rbx
    jne     .Louter1

# ------------------------------------------------------------------ part 2
# x2[:] += A row j * y_2[j], for j = 0..n-1  (i is the inner, contiguous index)
    xor     %r10d, %r10d            # j = 0
.Louter2:
    mov     %r10, %r12
    imul    %rbx, %r12              # r12 = j * n
    lea     (%r9,%r12,8), %r15      # r15 = &A[j*n]
    vbroadcastsd (%r8,%r10,8), %ymm2      # y_2[j] in all lanes
    xor     %r11d, %r11d            # i = 0
.Lvec2:
    lea     4(%r11), %rax
    cmp     %rbx, %rax              # i + 4 > n ?
    jg      .Ltail2
    vmovupd (%r15,%r11,8), %ymm1    # A[j][i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # * y_2[j]                  (rounded)
    vmovupd (%r14,%r11,8), %ymm3    # x2[i..i+3]
    vaddpd  %ymm1, %ymm3, %ymm3     # += product                (rounded)
    vmovupd %ymm3, (%r14,%r11,8)
    add     $4, %r11
    jmp     .Lvec2
.Ltail2:
    cmp     %rbx, %r11              # i >= n ?
    jae     .Lnextj
.Ltail2_loop:
    vmovsd  (%r15,%r11,8), %xmm1    # A[j][i]
    vmulsd  %xmm2, %xmm1, %xmm1     # * y_2[j]                  (rounded)
    vaddsd  (%r14,%r11,8), %xmm1, %xmm1   # x2[i] += product    (rounded)
    vmovsd  %xmm1, (%r14,%r11,8)
    inc     %r11
    cmp     %r11, %rbx
    jne     .Ltail2_loop
.Lnextj:
    inc     %r10
    cmp     %r10, %rbx
    jne     .Louter2

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt
