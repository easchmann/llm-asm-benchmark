# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes  q = A * p   and   s = A^T * r,
# where A is an n x m row-major matrix, p/r are the input vectors and
# s/q are the (undefined on entry) output vectors.
#
# Strategy: one pass over the rows of A.
#   For each row i:
#     q[i] = sum_j A[i][j] * p[j]          (dot product)
#     s[j] += A[i][j] * r[i]   for all j   (axpy scaled by r[i])
#
# Vectorized with AVX2 (4 doubles per 256-bit register), with a scalar
# tail for m % 4 leftover columns. Both kernels share one load of the
# A row chunk.

    .text
    .globl bicg
    .type bicg, @function
bicg:
    # 7th argument (r) lives at 8(%rsp) on entry (above the return address).
    mov     rbx, [rsp+8]        # rbx = r
    push    rbx                 # callee-saved registers
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi            # r12 = m
    mov     r13, rsi            # r13 = n (row loop counter)
    mov     r14, rdi
    shl     r14, 3              # r14 = m * 8 (row stride of A in bytes)
    mov     r15, r9             # r15 = p
    # rdx = A (advanced by one row per iteration)
    # rcx = s (fixed base, offset addressing)
    # r8  = q (advanced by one element per iteration)

    vxorpd  ymm0, ymm0, ymm0

    # ---------------- zero s (m doubles) ----------------
    mov     rax, r14
    and     rax, -32            # bytes covered by full 32-byte blocks
    xor     r10d, r10d
.zvec:
    vmovupd [rcx+r10], ymm0
    add     r10, 32
    cmp     r10, rax
    jb      .zvec
    mov     r10, rax
.ztail:
    vmovsd  [rcx+r10], xmm0     # low lane of ymm0 is 0.0
    add     r10, 8
    cmp     r10, r14
    jb      .ztail

    # ---------------- main loop over rows ----------------
.row:
    vmovsd  xmm7, [rbx]         # xmm7 = r[i]
    vbroadcastsd ymm1, xmm7     # ymm1 = r[i] in all lanes

    vxorpd  ymm2, ymm2, ymm2    # vector accumulator for q[i]
    vxorpd  xmm6, xmm6, xmm6    # scalar accumulator for q[i] (tail)

    xor     r10d, r10d          # r10 = byte offset j*8 within the row
    mov     rax, r14
    and     rax, -32            # end of the full-block region

.vloop:
    vmovupd ymm0, [rdx+r10]     # A[i][j .. j+3]
    vmovupd ymm4, [r15+r10]     # p[j .. j+3]
    vmulpd  ymm3, ymm0, ymm1    # A * r[i]
    vmulpd  ymm4, ymm4, ymm0    # p * A
    vaddpd  ymm2, ymm2, ymm4    # accumulate dot product
    vmovupd ymm5, [rcx+r10]     # s[j .. j+3]
    vaddpd  ymm5, ymm5, ymm3    # s += A * r[i]
    vmovupd [rcx+r10], ymm5
    add     r10, 32
    cmp     r10, rax
    jb      .vloop

    mov     r10, rax
.tail:                          # scalar tail (0..3 elements)
    vmovsd  xmm0, [rdx+r10]     # A[i][j]
    vmulsd  xmm0, xmm0, xmm1    # A * r[i]
    vmovsd  xmm3, [rcx+r10]     # s[j]
    vaddsd  xmm3, xmm3, xmm0
    vmovsd  [rcx+r10], xmm3
    vmovsd  xmm4, [r15+r10]     # p[j]
    vmulsd  xmm0, xmm0, xmm4    # A * r[i] * p[j]
    vaddsd  xmm6, xmm6, xmm0    # accumulate dot product
    add     r10, 8
    cmp     r10, r14
    jb      .tail

    # horizontal sum of ymm2 + scalar tail -> q[i]
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vhaddpd xmm2, xmm2, xmm2    # lane 0 = total of the 4 lanes
    vaddsd  xmm2, xmm2, xmm6
    vmovsd  [r8], xmm2          # q[i] = dot(A[i][:], p)

    add     r8, 8               # next q element
    add     rbx, 8              # next r element
    add     rdx, r14            # next row of A
    dec     r13
    jnz     .row

    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
    .size bicg, .-bicg
