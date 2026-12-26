# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = beta*C + alpha * A * A^T, restricted to the lower triangle
# (including the diagonal) of the n x n matrix C, where A is n x m, both
# row-major. Entries of C above the diagonal are left unchanged.
#
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Fixes over the previous version:
#  - The scalar tail was accumulated with vaddsd into xmm2, which (as a
#    VEX-128 instruction) zeroes the upper 128 bits of ymm2, destroying
#    lanes d2/d3 before the reduction. The tail is now accumulated in a
#    separate register (xmm4) and added after the reduction.
#  - The row-j pointer started at row i of A instead of row 0; it now
#    starts at the A base pointer (kept in rbp).
#  - Rows of A are loaded into registers with vmovups before multiplying,
#    so unaligned rows never hit the 32-byte alignment requirement of
#    VEX-encoded vmulpd with a memory operand.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push %rbx
    push %rbp

    mov  %rsi, %rbx         # rbx = m & -4 (largest multiple of 4 <= m)
    and  $-4, %rbx
    mov  %rcx, %rbp         # rbp = A base pointer (never changes)
    mov  %rdx, %r9          # r9 = current row of C (starts at C)
    mov  %rcx, %r8          # r8 = row i of A
    xor  %edx, %edx         # rdx = i = 0

.Lrow:                      # ---- for each row i ----
    mov  %rbp, %r10         # r10 = row j of A (restarts at A[0] every row)
    xor  %r11d, %r11d       # r11 = j = 0

.Lcol:                      # ---- for each column j <= i ----
    # dot product d = sum_k A[i][k] * A[j][k]
    vxorps %ymm2, %ymm2, %ymm2      # vector accumulator (4 lanes)
    vxorps %xmm4, %xmm4, %xmm4      # scalar-tail accumulator
    xor  %eax, %eax         # rax = k = 0

.Ldot_vec:                  # vector part: k < (m & -4), 4 doubles at a time
    cmp  %rbx, %rax
    jae  .Ldot_scalar
    vmovups (%r8,%rax,8), %ymm3     # row i of A
    vmovups (%r10,%rax,8), %ymm5    # row j of A
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add  $4, %rax
    jmp  .Ldot_vec

.Ldot_scalar:               # scalar tail: (m & -4) <= k < m
    cmp  %rsi, %rax
    jae  .Ldot_done
    vmovsd  (%r8,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4     # accumulate tail separately (keeps ymm2)
    inc  %rax
    jmp  .Ldot_scalar

.Ldot_done:
    # reduce the 4 lanes of ymm2 to a single scalar in xmm2[0]
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [d2, d3]
    vaddpd  %xmm3, %xmm2, %xmm2     # xmm2 = [d0+d2, d1+d3]
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2 = [d0+d1+d2+d3, ...]

    vaddsd  %xmm4, %xmm2, %xmm2     # add the scalar-tail sum -> full d

    # C[i][j] = beta * C[i][j] + alpha * d
    vmovsd  (%r9,%r11,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # beta * C[i][j]
    vmulsd  %xmm2, %xmm0, %xmm3     # alpha * d
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r11,8)

    lea  (%r10,%rsi,8), %r10        # next row j of A (+ 8*m bytes)
    inc  %r11                       # j++
    cmp  %rdx, %r11
    jle  .Lcol                      # loop while j <= i

.Lcol_done:
    lea  (%r9,%rdi,8), %r9          # next row of C (+ 8*n bytes)
    lea  (%r8,%rsi,8), %r8          # next row i of A (+ 8*m bytes)
    inc  %rdx                       # i++
    cmp  %rdi, %rdx
    jb   .Lrow                      # loop while i < n

    pop  %rbp
    pop  %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
