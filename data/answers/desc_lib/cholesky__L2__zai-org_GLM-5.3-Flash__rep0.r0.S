# long cholesky(long n, double *A)
#
# In-place Cholesky factorization A = L * L^T of an n x n symmetric
# matrix, stored row-major. Only elements with i >= j are read. On
# success returns 0 and stores L in the lower triangle. If the leading
# (k+1)x(k+1) submatrix is not positive definite, returns k+1.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses VEX-encoded (AVX) instructions only; no AVX-512, no calls.

    .text
    .globl  cholesky
    .type   cholesky, @function

# Register usage:
#   rbp : n
#   rsi : base pointer of A
#   r12 : i   (row being processed)
#   r13 : j   (column being processed)
#   r14 : k   (dot-product index)
#   r15 : pointer to row i        (A + i*n)
#   rbx : pointer to row j        (A + j*n)
#   rax : scratch
#   xmm0: running sum / final value
#   xmm1-xmm2, ymm1-ymm3: scratch

cholesky:
    push  %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    mov   %rdi, %rbp              # rbp = n
    xor   %r12d, %r12d            # i = 0

.Li_loop:                         # ---- for i = 0 .. n-1 ----
    # r15 = A + i*n
    mov   %r12, %rax
    imul  %rbp, %rax
    lea   (%rsi,%rax,8), %r15

    xor   %r13d, %r13d            # j = 0

.Lj_loop:                         # ---- for j = 0 .. i ----
    # rbx = A + j*n
    mov   %r13, %rax
    imul  %rbp, %rax
    lea   (%rsi,%rax,8), %rbx

    # sum = A[i][j]
    vmovsd (%r15,%r13,8), %xmm0

    # ---- sum -= sum_{k=0}^{j-1} A[i][k] * A[j][k] ----
    # 4-wide AVX part over k = 0 .. (j & ~3)-1
    xor   %r14d, %r14d            # k = 0
    mov   %r13, %rax
    and   $-4, %rax               # end of full 4-element blocks
    test  %rax, %rax
    je    .Lscalar_tail

    vxorpd %ymm3, %ymm3, %ymm3    # negated accumulator
.Lvec_loop:
    cmp   %rax, %r14
    jae   .Lvec_reduce
    vmovupd (%r15,%r14,8), %ymm1  # A[i][k .. k+3]
    vmovupd (%rbx,%r14,8), %ymm2  # A[j][k .. k+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vsubpd %ymm1, %ymm3, %ymm3    # acc -= A[i][k..k+3]*A[j][k..k+3]
    add   $4, %r14
    jmp   .Lvec_loop

.Lvec_reduce:
    vhaddpd %ymm3, %ymm3, %ymm3   # pairwise horizontal add
    vhaddpd %ymm3, %ymm3, %ymm3   # all lanes = -(sum of products)
    vzeroupper
    vaddsd %xmm3, %xmm0, %xmm0    # sum += negated dot product

.Lscalar_tail:                    # scalar loop for remaining k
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

    # ---- off-diagonal: A[i][j] = sum / A[j][j] ----
    vdivsd (%rbx,%r13,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r13,8)
    jmp   .Lj_next

.Ldiag:
    # ---- diagonal: A[i][i] = sqrt(sum); require sum > 0 ----
    vxorpd %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0          # flags: xmm0 vs 0.0 (NaN -> unordered)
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
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

.Lfail:
    lea   1(%r12), %rax           # return i + 1 == k + 1
    jmp   .Lret

    .size   cholesky, .-cholesky
