# =============================================================================
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   for i = 0 .. n-1:   x1[i] += sum_j A[i*n + j] * y_1[j]     (row i of A)
#   for i = 0 .. n-1:   x2[i] += sum_j A[j*n + i] * y_2[j]     (column i of A)
#
# Part 2 is evaluated as one scaled row update per j
#     x2[i] += A[j*n + i] * y_2[j]   (fixed j, all i)
# so that A is always streamed row-major.
#
# System V AMD64 args: %rdi=n  %rsi=x1  %rdx=x2  %rcx=y_1  %r8=y_2  %r9=A
# Only AVX instructions are used (no AVX-512), all accesses unaligned.
#
# Register usage:
#   r13 = n, r12 = n rounded down to 8, r14 = n rounded down to 4
#   rsi = &x1[i] (part 1)      rdx = x2 base (part 2, fixed)
#   rcx = y_1 (fixed), r8 = &y_2[j] (part 2), r9 = &A[cur_row], r10 = A base
#   r11 = loop bound sentinel, rbx = inner loop index
# =============================================================================

    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 5
mvt:
    endbr64
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movl    %edi, %r13d             # r13 = n (zero-extended)
    movq    %r9,  %r10              # r10 = A base pointer
    movq    %r13, %r12
    andq    $-8,  %r12              # r12 = n rounded down to a multiple of 8
    movq    %r13, %r14
    andq    $-4,  %r14              # r14 = n rounded down to a multiple of 4
    leaq    (%rsi,%r13,8), %r11     # r11 = one past the last element of x1

# =================== part 1:  x1[i] += dot(row i of A, y_1) ===================
.Lp1_row:
    cmpq    %r11, %rsi
    jae     .Lp1_done
    vxorpd  %ymm3, %ymm3, %ymm3     # acc A: j = 0..3 (mod 8)
    vxorpd  %ymm4, %ymm4, %ymm4     # acc B: j = 4..7 (mod 8)
    vxorpd  %xmm5, %xmm5, %xmm5     # accumulator for the vector-4 and tail part
    xorl    %ebx, %ebx              # j = 0
    .p2align 5
.Lp1_vec8:
    cmpq    %r12, %rbx
    jae     .Lp1_vec4
    vmovupd (%r9,%rbx,8),  %ymm0    # A[i][j .. j+3]
    vmulpd  (%rcx,%rbx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd 32(%r9,%rbx,8),  %ymm0  # A[i][j+4 .. j+7]
    vmulpd  32(%rcx,%rbx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $8, %rbx
    jmp     .Lp1_vec8
.Lp1_vec4:
    cmpq    %r14, %rbx
    jae     .Lp1_tail
    vmovupd (%r9,%rbx,8),  %xmm0    # A[i][j .. j+1]
    vmulpd  (%rcx,%rbx,8), %xmm0, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    vmovupd 16(%r9,%rbx,8),  %xmm0  # A[i][j+2 .. j+3]
    vmulpd  16(%rcx,%rbx,8), %xmm0, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    addq    $4, %rbx
    jmp     .Lp1_vec4
.Lp1_tail:
    cmpq    %r13, %rbx
    jae     .Lp1_comb
    vmovsd  (%rcx,%rbx,8), %xmm0    # y_1[j]
    vmulsd  (%r9,%rbx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5
    incq    %rbx
    jmp     .Lp1_tail
.Lp1_comb:
    vaddpd  %ymm4, %ymm3, %ymm3     # merge the two 256-bit accumulators
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0     # pair up the partial sums
    vaddpd  %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # row total into every lane
    vaddsd  (%rsi), %xmm0, %xmm0    # += x1[i]
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    leaq    (%r9,%r13,8), %r9       # r9 -> next row of A
    jmp     .Lp1_row
.Lp1_done:

# ============ part 2:  for each j:  x2[i] += A[j][i] * y_2[j] =============
    movq    %r10, %r9               # r9 -> row 0 of A
    leaq    (%r8,%r13,8), %r11      # r11 = one past the last element of y_2
.Lp2_row:
    cmpq    %r11, %r8               # loop while y_2[j] exists (r8 advances!)
    jae     .Lp2_done
    vbroadcastsd (%r8), %ymm2       # ymm2 = [y_2[j], y_2[j], y_2[j], y_2[j]]
    xorl    %ebx, %ebx              # i = 0
    .p2align 5
.Lp2_vec8:
    cmpq    %r12, %rbx
    jae     .Lp2_vec4
    vmovupd (%rdx,%rbx,8), %ymm0    # x2[i .. i+3]
    vmulpd  (%r9,%rbx,8),  %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rbx,8)
    vmulpd  32(%r9,%rbx,8),  %ymm2, %ymm1   # A[j][i+4 .. i+7] * y_2[j]
    vaddpd  32(%rdx,%rbx,8), %ymm1, %ymm0
    vmovupd %ymm0, 32(%rdx,%rbx,8)
    addq    $8, %rbx
    jmp     .Lp2_vec8
.Lp2_vec4:
    cmpq    %r14, %rbx
    jae     .Lp2_tail
    vmulpd  (%r9,%rbx,8), %xmm2, %xmm0      # A[j][i .. i+1] * y_2[j]
    vaddpd  (%rdx,%rbx,8), %xmm0, %xmm0
    vmovupd %xmm0, (%rdx,%rbx,8)
    vmulpd  16(%r9,%rbx,8), %xmm2, %xmm0    # A[j][i+2 .. i+3] * y_2[j]
    vaddpd  16(%rdx,%rbx,8), %xmm0, %xmm0
    vmovupd %xmm0, 16(%rdx,%rbx,8)
    addq    $4, %rbx
    jmp     .Lp2_vec4
.Lp2_tail:
    cmpq    %r13, %rbx
    jae     .Lp2_next
    vmovsd  (%rdx,%rbx,8), %xmm0
    vmulsd  (%r9,%rbx,8), %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rbx,8)
    incq    %rbx
    jmp     .Lp2_tail
.Lp2_next:
    addq    $8, %r8                 # &y_2[j+1]
    leaq    (%r9,%r13,8), %r9       # r9 -> next row of A
    jmp     .Lp2_row
.Lp2_done:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
