# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   for i in 0..n-1: x1[i] += sum_j A[i*n+j] * y_1[j]   (dot product, row access)
#   for i in 0..n-1: x2[i] += sum_j A[j*n+i] * y_2[j]
#
# The second loop is restructured so that j is the outer loop and i the
# inner one: each iteration is a contiguous row-saxpy
#   x2[:] += A[j][:] * y_2[j]
# which preserves the accumulation order of j for every element x2[i].
#
# NOTE: the scalar tail of part 1 must accumulate into a *separate*
# register: VEX-128 ops zero the upper bits of the destination YMM, so
# touching xmm0 directly in the tail would destroy lanes 1..3 of the
# vector accumulator.

    .text
    .globl  mvt
    .type   mvt, @function

# Register map (System V AMD64):
#   n   -> rdi  (saved in %rbx)
#   x1  -> rsi
#   x2  -> rdx  (saved in %r14 for the second part)
#   y_1 -> rcx
#   y_2 -> r8
#   A   -> r9
#   r10 = loop index, r11 = inner index, r12/r15 = row pointers, rax scratch

mvt:
    push    %rbx
    push    %r12
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = n

# ------------------------------------------------------------------ part 1
# x1[i] += dot(A row i, y_1)
    xor     %r10d, %r10d            # i = 0
.Louter1:
    mov     %r10, %r12
    imul    %rbx, %r12              # i * n
    lea     (%r9,%r12,8), %r12      # r12 = &A[i*n]
    xor     %r11d, %r11d            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator (4 partial sums)
.Lvec1:
    lea     4(%r11), %rax
    cmp     %rbx, %rax              # j + 4 > n ?
    jg      .Ltail1
    vmovupd (%r12,%r11,8), %ymm1    # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r11
    jmp     .Lvec1
.Ltail1:
    cmp     %rbx, %r11              # j >= n ?
    jae     .Lred1
    vxorpd  %xmm4, %xmm4, %xmm4     # separate scalar tail accumulator
.Ltail1_loop:
    vmovsd  (%r12,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4     # do NOT touch xmm0 here (VEX zeroing!)
    inc     %r11
    cmp     %r11, %rbx
    jne     .Ltail1_loop
.Lred1:
    # horizontal reduction of the 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0     # add in the scalar tail sum
    # x1[i] = x1[i] + sum
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    inc     %r10
    cmp     %r10, %rbx
    jne     .Louter1

# ------------------------------------------------------------------ part 2
# x2[:] += A row j * y_2[j], for j = 0..n-1
    xor     %r10d, %r10d            # j = 0
    mov     %rdx, %r14              # r14 = x2 base
.Louter2:
    mov     %r10, %r12
    imul    %rbx, %r12              # j * n
    lea     (%r9,%r12,8), %r15      # r15 = &A[j*n]
    vbroadcastsd (%r8,%r10,8), %ymm2   # y_2[j] in all lanes
    xor     %r11d, %r11d            # i = 0
.Lvec2:
    lea     4(%r11), %rax
    cmp     %rbx, %rax              # i + 4 > n ?
    jg      .Ltail2
    vmovupd (%r15,%r11,8), %ymm1    # A[j][i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r14,%r11,8), %ymm3    # x2[i..i+3]
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%r11,8)
    add     $4, %r11
    jmp     .Lvec2
.Ltail2:
    cmp     %rbx, %r11              # i >= n ?
    jae     .Lnextj
.Ltail2_loop:
    vmovsd  (%r15,%r11,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r14,%r11,8), %xmm1, %xmm1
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
