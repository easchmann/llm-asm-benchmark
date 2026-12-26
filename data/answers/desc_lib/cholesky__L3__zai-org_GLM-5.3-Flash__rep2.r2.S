# cholesky.S
#
# long cholesky(long n, double *A)
#
# In-place Cholesky factorisation of an n x n symmetric matrix stored
# row-major (element (i,j) at A[i*n + j]).  Only the lower triangle
# (including the diagonal) is read; it is overwritten with the lower
# triangular factor L (positive diagonal).  Entries above the diagonal
# are left untouched.  Returns 0 on success, or k+1 where k is the
# smallest index for which the leading (k+1)x(k+1) block is not
# positive definite (in that case A may be partly overwritten).
#
# Algorithm (column k at a time, SIMD dot products on contiguous row
# segments):
#   for k = 0 .. n-1:
#       d = A[k][k] - sum_{s<k} L[k][s]^2
#       bail out with k+1 when d <= 0 (matrix is not positive definite)
#       L[k][k] = sqrt(d)
#       for i = k+1 .. n-1:
#           A[i][k] = (A[i][k] - sum_{s<k} L[i][s]*L[k][s]) / L[k][k]
#
# The value L[k][k] is kept live in %xmm1 across the calls to the
# .Ldot helper, therefore .Ldot MUST NOT clobber %xmm1 (it may use
# %xmm0, %xmm2, %xmm3, %xmm4 / their ymm counterparts freely).
#
# GNU assembler, AT&T syntax, x86-64 Linux, SysV ABI.
# Uses AVX (128/256-bit). No AVX-512, no external calls.

    .text
    .globl  cholesky
    .type   cholesky, @function
    .p2align 4
cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = n
    mov     %rsi, %rbp              # rbp = A
    xor     %r12d, %r12d            # k = 0

.Louter:
    mov     %r12, %rax
    imul    %rbx, %rax              # rax = k*n
    lea     (%rbp,%rax,8), %r13     # r13 = base of row k
    lea     (%r13,%rbx,8), %r14     # r14 = base of row k+1 (valid only if k+1 < n)

    # ---- diagonal element ----
    # d = A[k][k] - dot(row_k[0..k-1], row_k[0..k-1])
    mov     %r13, %r8               # helper arg: p1
    mov     %r13, %r9               # helper arg: p2
    mov     %r12, %r11              # helper arg: count = k
    call    .Ldot
    vmovsd  (%r13,%r12,8), %xmm1    # A[k][k]
    vsubsd  %xmm0, %xmm1, %xmm1     # d = A[k][k] - sum of squares
    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm1            # compare d with 0.0
    jbe     .Lfail                  # d <= 0 (or NaN/unordered) -> not positive definite
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r12,8)    # L[k][k] = sqrt(d)

    # ---- update column k below the diagonal ----
    lea     1(%r12), %r15           # i = k + 1
.Linner:
    cmp     %rbx, %r15
    jae     .Linner_done            # i >= n -> done with this column
    # A[i][k] = (A[i][k] - dot(row_i[0..k-1], row_k[0..k-1])) / L[k][k]
    mov     %r14, %r8               # helper arg: p1 = row i
    mov     %r13, %r9               # helper arg: p2 = row k
    mov     %r12, %r11              # helper arg: count = k
    call    .Ldot
    vmovsd  (%r14,%r12,8), %xmm2    # A[i][k]
    vsubsd  %xmm0, %xmm2, %xmm2     # A[i][k] - dot
    vdivsd  %xmm1, %xmm2, %xmm2     # / L[k][k]      (xmm1 still holds L[k][k])
    vmovsd  %xmm2, (%r14,%r12,8)    # store L[i][k]
    lea     (%r14,%rbx,8), %r14     # advance to next row
    inc     %r15
    jmp     .Linner
.Linner_done:
    inc     %r12
    cmp     %rbx, %r12
    jb      .Louter                 # k < n -> next column

    xor     %eax, %eax              # return 0
    jmp     .Lret
.Lfail:
    lea     1(%r12), %rax           # return k + 1
.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cholesky, .-cholesky

# ---------------------------------------------------------------------------
# .Ldot -- internal dot-product helper (local label, not exported)
#
#   in:  %r8  = p1  (pointer to first row segment)
#        %r9  = p2  (pointer to second row segment)
#        %r11 = count (number of doubles, >= 0)
#   out: %xmm0 = sum_{s < count} p1[s] * p2[s]
#
#   clobbers: %rax, %r10, %r11, xmm0, xmm2, xmm3, xmm4 (and ymm forms).
#             IMPORTANT: does NOT touch %xmm1, which the caller keeps
#             live (it holds L[k][k] across the call in the inner loop).
#
#   Handles any count: 256-bit vector loop in chunks of 4 doubles,
#   scalar cleanup for the remaining 1-3 elements, then horizontal
#   reduction.
# ---------------------------------------------------------------------------
    .p2align 4
.Ldot:
    vxorpd  %xmm0, %xmm0, %xmm0     # vector accumulator (zeroes all of ymm0)
    mov     %r11, %r10
    and     $3, %r10                # scalar remainder count (count & 3)
    and     $-4, %r11               # vector count (multiple of 4)
    lea     (%r8,%r11,8), %rax      # end pointer for vector part
.Ldot_vec:
    cmp     %rax, %r8
    jae     .Ldot_scalar
    vmovupd (%r8), %ymm2
    vmovupd (%r9), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %r8
    add     $32, %r9
    jmp     .Ldot_vec
.Ldot_scalar:
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator for remainder
    test    %r10, %r10
    jz      .Ldot_hsum
.Ldot_scalar_loop:
    vmovsd  (%r8), %xmm2
    vmulsd  (%r9), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    add     $8, %r8
    add     $8, %r9
    dec     %r10
    jnz     .Ldot_scalar_loop
.Ldot_hsum:
    vextractf128 $1, %ymm0, %xmm4   # high 128 bits of the vector sum
    vaddpd  %xmm4, %xmm0, %xmm0     # combine the two 128-bit partial sums
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add: total in lane 0
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar remainder
    ret

    .section .note.GNU-stack,"",@progbits
