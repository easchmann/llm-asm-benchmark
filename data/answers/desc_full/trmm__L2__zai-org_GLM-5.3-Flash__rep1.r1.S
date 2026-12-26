# ----------------------------------------------------------------------------
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
#   B = alpha * A^T * B
#
# A: m x m unit lower triangular, row-major; only entries A[k][i] (k > i)
#    may be read (all other entries of A are arbitrary and never touched).
# B: m x n row-major, overwritten in place.
#
# Computation:
#   (A^T B)[i][j] = sum_k A^T[i][k] * B[k][j]
#                 = B[i][j] + sum_{k>i} A[k][i] * B[k][j]
# So for each row i (ascending), each column block j:
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
# Rows are processed in ascending order, so when row i is computed the rows
# k > i are still untouched (original) values -- valid in place.
#
# Vectorization is over the column index j (B rows are contiguous), using
# 4-double (ymm) blocks, an xmm pair for a 2-double tail and a scalar for a
# possible last element.  AVX/AVX2, no AVX-512.
#
# Register map:
#   rdi = m, rsi = n, xmm0 = alpha, rcx = B   (System V args; rdx = A only
#   at entry, right after which the A column walker r13 is initialized)
#   rbx = (n & ~3) * 8   bytes of full ymm blocks per row
#   r15 = n & 3          remainder elements
#   r10 = i              current row of B being produced
#   r12 = &B[i*n]        current output row
#   r13 = &A[i+1][i]     base of the column of A below the diagonal;
#                        starts at &A[1][0] and advances by 8*(m+1) per i,
#                        since &A[i+1][i] = A + ((i+1)*m + i)*8
#   r14 = &B[(i+1)*n]    first source row, at current column offset
#   r11 = kcount = m-1-i number of source rows for row i
#   rax = column walker on output row, r9 = end of ymm part of row i
#   r8  = walking &A[k][i], rbp = walking &B[k*n] + offset, rdx = k counter
#   ymm4/xmm4 = broadcast alpha, ymm1/2/3 and xmm1/2/3 = temporaries
# ----------------------------------------------------------------------------
    .text
    .globl trmm
    .type  trmm, @function
trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rbx = ((n & ~3) * 8): bytes of whole 4-double blocks in each B row
    mov  %rsi, %rbx
    and  $-4, %rbx
    shl  $3, %rbx
    # r15 = n & 3: leftover elements of each row
    mov  %rsi, %r15
    and  $3, %r15

    # alpha broadcast vector: xmm4 = [alpha, alpha], ymm4 = [alpha x 4]
    vmovddup   %xmm0, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

    xor  %r10, %r10                 # i = 0
    lea  (%rdx,%rdi,8), %r13        # r13 = &A[1][0] = &A[i+1][i] for i = 0

.Li_loop:
    # r12 = rowI = B + i*n        (output row)
    mov  %r10, %rax
    imul %rsi, %rax
    lea  (%rcx,%rax,8), %r12

    # r14 = B + (i+1)*n           (first source row, column offset 0)
    mov  %r10, %rax
    inc  %rax
    imul %rsi, %rax
    lea  (%rcx,%rax,8), %r14

    # r11 = kcount = m - i - 1    (number of source rows below row i)
    mov  %rdi, %r11
    sub  %r10, %r11
    dec  %r11

    # r13 = &A[i+1][i] has been advanced to the correct position already

    # rax = walker on output row, r9 = end of the whole-block part
    mov  %r12, %rax
    lea  (%r12,%rbx), %r9

    # ---------------- main j loop: 4 doubles at a time ----------------
.Lj_test:
    cmp  %r9, %rax
    jae  .Ltails
.Lj_block:
    vmovupd (%rax), %ymm3           # acc = B[i][j .. j+3]
    mov  %r11, %rdx                 # k counter copy
    test %rdx, %rdx
    je   .Lstore_blk
    mov  %r13, %r8                  # &A[i+1][i]
    mov  %r14, %rbp                 # &B[(i+1)*n] + joffset
.Lk_vec:
    vbroadcastsd (%r8), %ymm1       # a = A[k][i]
    vmovupd (%rbp), %ymm2           # B[k][j .. j+3]
    vmulpd %ymm1, %ymm2, %ymm2      # a * B[k][j..]
    vaddpd %ymm2, %ymm3, %ymm3      # acc += ...
    lea  (%r8,%rdi,8), %r8          # next A element: += 8*m
    lea  (%rbp,%rsi,8), %rbp        # next B row:    += 8*n
    dec  %rdx
    jnz  .Lk_vec
.Lstore_blk:
    vmulpd %ymm4, %ymm3, %ymm3      # acc *= alpha
    vmovupd %ymm3, (%rax)           # B[i][j..j+3] = acc
    add  $32, %rax
    add  $32, %r14
    cmp  %r9, %rax
    jb   .Lj_block

    # ---------------- tails (n & 3 leftover columns) ----------------
.Ltails:
    test %r15, %r15
    je   .Lnext_i
    cmp  $2, %r15
    jb   .Ltail_scalar

    # --- 2-double tail with xmm ---
    mov  %r11, %rdx
    mov  %r13, %r8
    mov  %r14, %rbp
    vmovupd (%rax), %xmm1           # acc pair
    test %rdx, %rdx
    je   .Lstore_pair
.Lk_pair:
    vmovddup (%r8), %xmm2           # a = A[k][i] broadcast
    vmovupd (%rbp), %xmm3           # B[k][j..j+1]
    vmulpd %xmm2, %xmm3, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    lea  (%r8,%rdi,8), %r8
    lea  (%rbp,%rsi,8), %rbp
    dec  %rdx
    jnz  .Lk_pair
.Lstore_pair:
    vmulpd %xmm4, %xmm1, %xmm1
    vmovupd %xmm1, (%rax)
    add  $16, %rax
    add  $16, %r14

.Ltail_scalar:
    # --- 1-double tail ---
    test $1, %r15
    je   .Lnext_i
    mov  %r11, %rdx
    mov  %r13, %r8
    mov  %r14, %rbp
    vmovsd (%rax), %xmm1            # acc scalar
    test %rdx, %rdx
    je   .Lstore_one
.Lk_one:
    vmovddup (%r8), %xmm2           # a = A[k][i]
    vmovsd (%rbp), %xmm3            # B[k][j]
    vmulpd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    lea  (%r8,%rdi,8), %r8
    lea  (%rbp,%rsi,8), %rbp
    dec  %rdx
    jnz  .Lk_one
.Lstore_one:
    vmulpd %xmm4, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)

.Lnext_i:
    inc  %r10
    # advance r13: &A[(i+1)+1][(i+1)] = r13 + 8*(m+1)
    lea  1(%rdi), %rax
    lea  (%r13,%rax,8), %r13
    cmp  %rdi, %r10
    jb   .Li_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size trmm, .-trmm
