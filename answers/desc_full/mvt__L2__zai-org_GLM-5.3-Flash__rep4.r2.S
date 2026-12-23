# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]   (x1 += A * y_1)
#   x2[j] += sum_i A[i*n + j] * y_2[i]   (x2 += A^T * y_2)
#
# Phase 1 walks the rows of A accumulating a 4-wide dot product with y_1,
# then adds the horizontally-reduced sum to x1[i].
# Phase 2 again walks the rows of A, scaling each row by broadcast y_2[i]
# and adding it in place into x2[0..n-1].
#
# IMPORTANT pitfall handled here: VEX-encoded 128-bit (xmm-destination)
# instructions zero the upper 128 bits of their destination YMM register.
# Therefore the scalar tail accumulation uses its own zeroed accumulator
# register (xmm5) and the high half of the vector accumulator (ymm0) is
# extracted BEFORE any xmm-destination write to xmm0.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI. AVX/AVX2 only.

    .text
    .p2align 4
    .globl mvt
    .type mvt, @function

# Register assignment:
#   rdi : n                      (kept whole run)
#   rsi : x1 base                (kept whole run)
#   rcx : y_1 base               (kept whole run)
#   r8  : y_2 base               (kept whole run)
#   r13 : x2 base                (callee-saved)
#   r15 : A base                 (callee-saved)
#   rbx : i (row index)          (callee-saved)
#   r12 : &A[i*n], advances by 8*n per row (callee-saved)
#   r14 : row end pointer        (scratch, recomputed per row)
#   r10 : vector-loop end        (scratch)
#   r11 : y_1 / x2 run pointer   (scratch)
#   rax : A-row run pointer      (scratch)
#   rdx : x2 run pointer in phase 2 (scratch)
#   ymm0 : vector dot accumulator (phase 1)
#   xmm5 : scalar tail accumulator (phase 1)
#   ymm1 : y_2[i] broadcast (phase 2)
#   ymm2/ymm3/yms1 : scratch

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdx, %r13                  # r13 = x2 base
    mov %r9,  %r15                  # r15 = A base

    # ================= Phase 1: x1[i] += dot(A row i, y_1) =================
    xor %ebx, %ebx                  # i = 0
    mov %r15, %r12                  # r12 = &A[0*n]

.Lp1_row:
    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = 0 (4-wide dot accumulator)
    mov %rcx, %r11                  # r11 = &y_1[0]
    mov %r12, %rax                  # rax = &A[i*n]
    lea (%r12,%rdi,8), %r14         # r14 = row end (&A[i*n] + 8*n)
    mov %rdi, %r10
    and $-4, %r10                   # 4*floor(n/4)
    shl $3, %r10                    # byte count of vector part
    add %rax, %r10                  # r10 = vector-loop end pointer

.Lp1_vec:
    cmp %r10, %rax
    jae .Lp1_tail

    vmovupd (%rax), %ymm1           # A[i][j..j+3]
    vmulpd  (%r11), %ymm1, %ymm2    # A[i][j..] * y_1[j..]
    vaddpd  %ymm2, %ymm0, %ymm0     # accumulate
    add $32, %rax
    add $32, %r11
    jmp .Lp1_vec

.Lp1_tail:
    vxorpd %xmm5, %xmm5, %xmm5      # separate scalar accumulator (zero once)
    cmp %r14, %rax
    jae .Lp1_sum
.Lp1_tail_loop:
    vmovsd (%rax), %xmm1            # A[i][j]
    vmulsd (%r11), %xmm1, %xmm2     # A[i][j] * y_1[j]
    vaddsd %xmm2, %xmm5, %xmm5      # accumulate (does NOT touch ymm0)
    add $8, %rax
    add $8, %r11
    cmp %r14, %rax
    jb .Lp1_tail_loop

.Lp1_sum:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = {s2, s3} (BEFORE xmm-dest write to xmm0)
    vaddsd %xmm5, %xmm0, %xmm0      # lane0 = s0 + tail-sum
    vaddpd %xmm1, %xmm0, %xmm0      # {s0+tail+s2, s1+s3}
    vhaddpd %xmm0, %xmm0, %xmm1     # xmm1 lane0 = grand total
    vaddsd (%rsi,%rbx,8), %xmm1, %xmm2   # += x1[i]
    vmovsd %xmm2, (%rsi,%rbx,8)          # x1[i] = result

    inc %rbx
    lea (%r12,%rdi,8), %r12         # next A row
    cmp %rdi, %rbx
    jb .Lp1_row

    # ================= Phase 2: x2[j] += sum_i A[i][j]*y_2[i] =================
    # Per row: broadcast y_2[i], then x2[0..n-1] += y_2[i] * A[i][0..n-1].
    xor %ebx, %ebx                  # i = 0
    mov %r15, %r12                  # back to row 0

.Lp2_row:
    vbroadcastsd (%r8,%rbx,8), %ymm1    # ymm1 = y_2[i] in all lanes
    mov %r13, %rdx                  # rdx = &x2[0] (reset every row)
    mov %r12, %rax                  # rax = &A[i*n]
    lea (%r12,%rdi,8), %r14         # row end
    mov %rdi, %r10
    and $-4, %r10
    shl $3, %r10
    add %rax, %r10                  # vector-loop end

.Lp2_vec:
    cmp %r10, %rax
    jae .Lp2_tail

    vmovupd (%rax), %ymm2           # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3     # y_2[i] * A[i][j..]
    vaddpd  (%rdx), %ymm3, %ymm3    # += x2[j..j+3]
    vmovupd %ymm3, (%rdx)
    add $32, %rax
    add $32, %rdx
    jmp .Lp2_vec

.Lp2_tail:
    cmp %r14, %rax
    jae .Lp2_next
.Lp2_tail_loop:
    vmovsd (%rax), %xmm2            # A[i][j]
    vmulsd %xmm1, %xmm2, %xmm3      # y_2[i] * A[i][j]   (xmm1 only read -> safe)
    vaddsd (%rdx), %xmm3, %xmm3     # += x2[j]
    vmovsd %xmm3, (%rdx)
    add $8, %rax
    add $8, %rdx
    cmp %r14, %rax
    jb .Lp2_tail_loop

.Lp2_next:
    inc %rbx
    lea (%r12,%rdi,8), %r12         # next A row
    cmp %rdi, %rbx
    jb .Lp2_row

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size mvt, .-mvt
