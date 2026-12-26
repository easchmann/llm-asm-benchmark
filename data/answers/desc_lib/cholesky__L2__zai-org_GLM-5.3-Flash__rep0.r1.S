# long cholesky(long n, double *A)
#
# In-place Cholesky factorization A = L * L^T of a symmetric n x n matrix
# stored row-major (element (i,j) at A[i*n + j]).  Only elements with
# i >= j are read.  On success A[i][j] = L[i][j] for i >= j (the upper
# triangle is untouched) and 0 is returned.  If the leading (k+1)x(k+1)
# submatrix is not positive definite, k + 1 is returned and A is partly
# overwritten.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) instructions; no AVX-512, no external calls.

    .text
    .globl  cholesky
    .type   cholesky, @function

# Register usage:
#   rbp : n
#   rsi : base pointer of A (unchanged)
#   r12 : i   (row being processed)
#   r13 : j   (column being processed)
#   r14 : k   (dot-product index)
#   r15 : pointer to row i   (&A[i*n])
#   rbx : pointer to row j   (&A[j*n])
#   rax, r10 : scratch
#   xmm0 : running sum
#   ymm1, ymm2 : block multiplicands / product
#   ymm4 : block product accumulator
#   xmm1..xmm3 : scalar scratch
#   (%rsp) .. 31(%rsp) : 32-byte scratch area for the horizontal reduce
#                            (allocated with `sub $40, %rsp`)

cholesky:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $40, %rsp

    mov   %rdi, %rbp              # rbp = n
    xor   %r12d, %r12d            # i = 0

.Li_loop:                         # ---- for i = 0 .. n-1 ----
    mov   %r12, %rax
    imul  %rbp, %rax              # rax = i*n
    lea   (%rsi,%rax,8), %r15     # r15 = &A[i][0]

    xor   %r13d, %r13d            # j = 0

.Lj_loop:                         # ---- for j = 0 .. i ----
    mov   %r13, %rax
    imul  %rbp, %rax              # rax = j*n
    lea   (%rsi,%rax,8), %rbx     # rbx = &A[j][0]

    vmovsd (%r15,%r13,8), %xmm0   # sum = A[i][j]

    # ---- sum -= sum_{k=0}^{j-1} L[i][k] * L[j][k] ----
    xor   %r14d, %r14d            # k = 0
    mov   %r13, %r10
    and   $-4, %r10               # number of k covered by full 4-element blocks
    test  %r10, %r10
    je    .Ltail

    vxorpd %ymm4, %ymm4, %ymm4    # accumulator = 0
.Lvec_loop:
    cmp   %r10, %r14
    jae   .Lreduce
    vmovupd (%r15,%r14,8), %ymm1  # A[i][k .. k+3]
    vmovupd (%rbx,%r14,8), %ymm2  # A[j][k .. k+3]
    vmulpd %ymm1, %ymm2, %ymm2    # product of both 4-vectors (commutative)
    vaddpd %ymm2, %ymm4, %ymm4    # acc += product (commutative)
    add   $4, %r14
    jmp   .Lvec_loop

.Lreduce:                         # horizontal sum of the 4 accumulator lanes
    vmovupd %ymm4, (%rsp)         # spill the 4 partial products
    vzeroupper
    vmovsd (%rsp), %xmm1
    vaddsd 8(%rsp), %xmm1, %xmm1
    vaddsd 16(%rsp), %xmm1, %xmm1
    vaddsd 24(%rsp), %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0    # sum -= (l0 + l1 + l2 + l3)

.Ltail:                           # scalar loop for the remaining k < j
    cmp   %r13, %r14
    jae   .Lk_done
.Lscalar_loop:
    vmovsd (%r15,%r14,8), %xmm1   # A[i][k]
    vmovsd (%rbx,%r14,8), %xmm2   # A[j][k]
    vmulsd %xmm2, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0    # sum -= A[i][k]*A[j][k]
    inc   %r14
    cmp   %r13, %r14
    jb    .Lscalar_loop

.Lk_done:
    cmp   %r12, %r13
    je    .Ldiag

    # ---- off-diagonal: A[i][j] = sum / L[j][j] ----
    vdivsd (%rbx,%r13,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r13,8)
    jmp   .Lj_next

.Ldiag:
    # ---- diagonal: A[i][i] = sqrt(sum); require sum > 0 ----
    vxorpd %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0          # compare sum with 0.0 (NaN -> unordered)
    jbe   .Lfail                  # sum <= 0.0 or NaN -> not positive definite
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r13,8)

.Lj_next:
    inc   %r13
    cmp   %r12, %r13
    jle   .Lj_loop                # while j <= i

    inc   %r12
    cmp   %rbp, %r12
    jl    .Li_loop                # while i < n

    xor   %eax, %eax              # return 0 (success)
.Lret:
    add   $40, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret

.Lfail:
    lea   1(%r12), %rax           # return i + 1 == k + 1
    jmp   .Lret

    .size   cholesky, .-cholesky
