# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]      (x1 += A * y_1)
#   x2[j] += sum_i A[i*n + j] * y_2[i]      (x2 += A^T * y_2)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX / AVX2 (FMA). No calls, no AVX-512.

    .text
    .p2align 4
    .globl mvt
    .type mvt, @function

# Register assignment (per row i of A):
#   rdi : n
#   rsi : x1 base
#   rdx : running pointer into x2 (points at x2[i*n] at row start)
#   rcx : y_1 base
#   r8  : y_2 base
#   r9  : running pointer to row i of A (points at A[i*n])
#   rbx : i (row counter)                       (callee-saved)
#   rax : running pointer into A row (element j)
#   r12 : running pointer into y_1 (element j)  (callee-saved)
#   r10 : vector loop end for A row
#   r14 : scalar row end                        (callee-saved)
#   ymm0 : dot-product accumulator for x1[i]
#   ymm1 : broadcast y_2[i]
#   ymm2/ymm3/ymm4/xmm2 : scratch

mvt:
    push %rbx
    push %r12
    push %r14

    test %rdi, %rdi
    jz .Ldone                        # n >= 1 guaranteed, but be safe

    xor %ebx, %ebx                   # i = 0

.Lrow_loop:
    # ---- per-row state ----
    vbroadcastsd (%r8,%rbx,8), %ymm1         # ymm1 = y_2[i] broadcast to all lanes
    vxorpd %xmm0, %xmm0, %xmm0               # ymm0 = 0 (dot-product accumulator)

    mov %rcx, %r12                           # r12 = &y_1[0]

    mov %rdi, %r10
    and $-4, %r10                            # floor(n, 4)
    lea (%r9,%r10,8), %r10                   # r10 = &A[i*n] + 8*floor(n,4)  (vector end)

    lea (%r9,%rdi,8), %r14                   # r14 = &A[i*n] + 8*n           (row end)
    mov %r9, %rax                            # rax = &A[i*n + 0]

    # ---- vectorized part: process 4 j's at a time ----
.Lvec_loop:
    cmp %r10, %rax
    jae .Ltail

    vmovupd (%rax), %ymm2                    # A[i][j..j+3]
    vfmadd231pd (%r12), %ymm2, %ymm0         # ymm0 += A[i][j..] * y_1[j..]
    vmovupd (%rdx), %ymm3                    # x2[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3          # ymm3 += y_2[i] * A[i][j..]
    vmovupd %ymm3, (%rdx)

    add $32, %rax
    add $32, %r12
    add $32, %rdx
    jmp .Lvec_loop

    # ---- scalar remainder (n mod 4 elements) ----
.Ltail:
    cmp %r14, %rax
    jae .Lhsum

    vmovsd (%rax), %xmm2                     # A[i][j]
    vfmadd231sd (%r12), %xmm2, %xmm0         # dot += A[i][j] * y_1[j]
    vmovsd (%rdx), %xmm4                     # x2[j]
    vfmadd231sd %xmm2, %xmm1, %xmm4          # xmm4 += y_2[i] * A[i][j]
    vmovsd %xmm4, (%rdx)

    add $8, %rax
    add $8, %r12
    add $8, %rdx
    jmp .Ltail

    # ---- horizontal sum of ymm0, then x1[i] += sum ----
.Lhsum:
    vextractf128 $1, %ymm0, %xmm2            # xmm2 = {s2, s3}
    vaddpd %xmm2, %xmm0, %xmm0               # xmm0 = {s0+s2, s1+s3}
    vhaddpd %xmm0, %xmm0, %xmm2              # xmm2 lane0 = total sum
    addsd (%rsi,%rbx,8), %xmm2               # += x1[i]
    vmovsd %xmm2, (%rsi,%rbx,8)              # x1[i] = result

    # ---- advance to next row ----
    inc %rbx
    lea (%r9,%rdi,8), %r9                    # A row pointer += n*8
    cmp %rdi, %rbx                           # rdx already advanced by n*8 in total
    jb .Lrow_loop

.Ldone:
    vzeroupper
    pop %r14
    pop %r12
    pop %rbx
    ret

    .size mvt, .-mvt
