# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   q[i] = sum_j A[i*m + j] * p[j]        (q = A * p,     n entries)
#   s[j] = sum_i A[i*m + j] * r[i]        (s = A^T * r,   m entries)
#
# A is n x m, row-major.  The function walks A row by row: one load of a
# row chunk A[i][j..j+3] is reused for both the dot product q[i] (kept in
# registers, stored once per row) and the streaming AXPY update of
# s[j..j+3] (s is zeroed up front).
#
# Uses only AVX1 (SSE2 Dread not needed).  Vector body: 4 doubles per
# iteration; scalar tail handles the remaining 1..3 elements.

    .text
    .globl bicg
    .type  bicg, @function
bicg:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  16(%rbp), %r10           # r10 = r   (7th argument, on the stack)
    mov  %rdi, %rbx               # rbx = m   (columns)
    mov  %rsi, %r12               # r12 = n   (rows, loop counter)
    mov  %rdx, %r13               # r13 = A (current row base pointer)
    mov  %r8,  %r14               # r14 = q (advances 8 bytes per row)
    mov  %r9,  %r15               # r15 = p
    # %rcx = s (4th argument)

    vpxor %xmm0, %xmm0, %xmm0     # zero vector (upper lane too)

    # ---- zero q (n doubles) ----
    mov  %r14, %rdi
    mov  %r12, %rsi
.Lzq4:
    cmp  $4, %rsi
    jb   .Lzqs
    vmovupd %ymm0, (%rdi)
    add  $32, %rdi
    sub  $4, %rsi
    jmp  .Lzq4
.Lzqs:
    test %rsi, %rsi
    jz   .Lzqdone
    vmovsd %xmm0, (%rdi)
    add  $8, %rdi
    sub  $1, %rsi
    jmp  .Lzqs
.Lzqdone:

    # ---- zero s (m doubles) ----
    mov  %rcx, %rdi
    mov  %rbx, %rsi
.Lzs4:
    cmp  $4, %rsi
    jb   .Lzss
    vmovupd %ymm0, (%rdi)
    add  $32, %rdi
    sub  $4, %rsi
    jmp  .Lzs4
.Lzss:
    test %rsi, %rsi
    jz   .Lzsdone
    vmovsd %xmm0, (%rdi)
    add  $8, %rdi
    sub  $1, %rsi
    jmp  .Lzss
.Lzsdone:

    # ---- main loop over the n rows of A ----
.Lrow:
    # ymm4 = r[i] broadcast to all 4 lanes (AVX1-only broadcast sequence)
    vmovsd   (%r10), %xmm4        # xmm4[0] = r[i]
    vmovddup %xmm4, %xmm4         # both 64-bit lanes = r[i]
    vinsertf128 $1, %xmm4, %ymm4, %ymm4   # ymm4 = [r[i],r[i],r[i],r[i]]

    vpxor %xmm5, %xmm5, %xmm5     # ymm5: vector accumulator for q[i]
    vpxor %xmm6, %xmm6, %xmm6     # xmm6: scalar accumulator for q[i] tail
    xor  %r11d, %r11d             # r11 = j = 0
    lea  -3(%rbx), %rdx           # rdx = m - 3 (vector loop limit)

    # Vector body: 4 doubles per iteration.
    # A single load of A[j..j+3] feeds both the q dot product and the s update.
.Lvloop:
    cmp  %rdx, %r11
    jae  .Lvtail
    vmovupd (%r13,%r11,8), %ymm1  # A[i*m + j .. +3]
    vmovupd (%r15,%r11,8), %ymm2  # p[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm3    # A * p
    vaddpd %ymm3, %ymm5, %ymm5    # accumulate into q[i]
    vmulpd %ymm4, %ymm1, %ymm1    # A * r[i]
    vaddpd (%rcx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r11,8)  # s[j..j+3] += A * r[i]
    add  $4, %r11
    jmp  .Lvloop

    # Scalar tail: j in [vector end, m)
.Lvtail:
    cmp  %rbx, %r11
    jae  .Lrowend
    vmovsd (%r13,%r11,8), %xmm1   # A[i*m + j]
    vmulsd (%r15,%r11,8), %xmm1, %xmm2   # A * p[j]
    vaddsd %xmm2, %xmm6, %xmm6    # accumulate into q[i]
    vmulsd %xmm4, %xmm1, %xmm3    # A * r[i]
    vaddsd (%rcx,%r11,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%r11,8)   # s[j] += A * r[i]
    inc  %r11
    jmp  .Lvtail

.Lrowend:
    # q[i] = horizontal sum of ymm5 plus scalar tail, store, advance q
    vextractf128 $1, %ymm5, %xmm1 # xmm1 = [c, d]
    vaddpd %xmm1, %xmm5, %xmm2    # xmm2 = [a+c, b+d]
    vhaddpd %xmm2, %xmm2, %xmm2   # lane0 = a+b+c+d
    vaddsd %xmm6, %xmm2, %xmm2    # add scalar tail
    vmovsd %xmm2, (%r14)          # q[i] = result
    add  $8, %r14

    # advance A row pointer by 8*m bytes, r by one element, next row
    mov  %rbx, %rax
    shl  $3, %rax
    add  %rax, %r13
    add  $8, %r10
    dec  %r12
    jnz  .Lrow

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
