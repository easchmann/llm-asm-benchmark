# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]      (x1 += A * y_1)
#   x2[j] += sum_i A[i*n + j] * y_2[i]      (x2 += A^T * y_2)
#
# For each row i we walk the element index j from 0..n-1:
#   x1[i] accumulates A[i][j]*y_1[j]  (scalar dot product, vectorized in 4s)
#   x2[j] is updated in place with A[i][j]*y_2[i]
# The x2 pointer is RESET to the x2 base at the start of every row, since
# every row touches the full x2[0..n-1] range.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 (SSE2 scalar ops). No calls, no AVX-512.

    .text
    .p2align 4
    .globl mvt
    .type mvt, @function

# Register assignment:
#   rdi : n
#   rsi : x1 base
#   rcx : y_1 base
#   r8  : y_2 base
#   r9  : running pointer to row i of A (starts at A, advances by n*8 per row)
#   rbx : i (row counter)                        (callee-saved)
#   r13 : x2 base                                (callee-saved)
#   rax : running pointer into A row (element j)
#   r12 : running pointer into y_1 (element j)   (callee-saved)
#   rdx : running pointer into x2 (element j), reset each row
#   r10 : vector-loop end for A row
#   r14 : scalar row end                         (callee-saved)
#   ymm0 : dot-product accumulator for x1[i]
#   ymm1 : y_2[i] broadcast to all lanes
#   ymm2/ymm3/ymm4/xmm2 : scratch

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov %rdx, %r13                      # r13 = x2 base (6th arg was in rdx->A ... no:
                                        # args: rdi=n rsi=x1 rdx=x2 rcx=y_1 r8=y_2 r9=A)
    xor %ebx, %ebx                      # i = 0

.Lrow_loop:
    # ---- per-row state ----
    vbroadcastsd (%r8,%rbx,8), %ymm1    # ymm1 = y_2[i] in all lanes
    vxorpd %ymm0, %ymm0, %ymm0          # ymm0 = 0 (dot-product accumulator)

    mov %rcx, %r12                      # r12 = &y_1[0]
    mov %r13, %rdx                      # rdx = &x2[0]  (reset every row!)
    mov %r9, %rax                       # rax = &A[i*n + 0]

    lea (%r9,%rdi,8), %r14              # r14 = &A[i*n] + 8*n      (row end)
    mov %rdi, %r10
    and $-4, %r10                       # r10 = 4*floor(n,4)
    shl $3, %r10                        # r10 = 8 * 4*floor(n,4)
    add %r9, %r10                       # r10 = &A[i*n] + 32*floor(n,4) (vector end)

    # ---- vectorized part: process 4 j's at a time ----
.Lvec_loop:
    cmp %r10, %rax
    jae .Ltail

    vmovupd (%rax), %ymm2               # A[i][j..j+3]
    vmulpd  (%r12), %ymm2, %ymm3        # A[i][j..] * y_1[j..]
    vaddpd  %ymm3, %ymm0, %ymm0         # dot accumulator
    vmulpd  %ymm1, %ymm2, %ymm3         # y_2[i] * A[i][j..]
    vaddpd  (%rdx), %ymm3, %ymm3        # += x2[j..j+3]
    vmovupd %ymm3, (%rdx)

    add $32, %rax
    add $32, %r12
    add $32, %rdx
    jmp .Lvec_loop

    # ---- scalar remainder (n mod 4 elements) ----
.Ltail:
    cmp %r14, %rax
    jae .Lhsum

    vmovsd (%rax), %xmm2                # A[i][j]
    vmulsd (%r12), %xmm2, %xmm4         # A[i][j] * y_1[j]
    vaddsd %xmm4, %xmm0, %xmm0          # dot accumulator
    vmulsd %xmm1, %xmm2, %xmm4          # y_2[i] * A[i][j]
    vaddsd (%rdx), %xmm4, %xmm4         # += x2[j]
    vmovsd %xmm4, (%rdx)

    add $8, %rax
    add $8, %r12
    add $8, %rdx
    jmp .Ltail

    # ---- horizontal sum of ymm0, then x1[i] += sum ----
.Lhsum:
    vextractf128 $1, %ymm0, %xmm2       # xmm2 = {s2, s3}
    vaddpd %xmm2, %xmm0, %xmm0          # xmm0 = {s0+s2, s1+s3}
    vhaddpd %xmm0, %xmm0, %xmm2         # xmm2 lane0 = s0+s1+s2+s3
    addsd (%rsi,%rbx,8), %xmm2          # += x1[i]
    vmovsd %xmm2, (%rsi,%rbx,8)         # x1[i] = result

    # ---- advance to next row ----
    inc %rbx
    lea (%r9,%rdi,8), %r9               # A row pointer += n*8
    cmp %rdi, %rbx
    jb .Lrow_loop

    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size mvt, .-mvt
