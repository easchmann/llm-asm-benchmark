    .text
    .globl  mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i][j] * y_1[j]      (row i of A dot y_1)
#   x2[j] += sum_i A[i][j] * y_2[i]      (column j of A dot y_2)
#
# Register usage (System V):
#   rdi = n            (kept as upper bound for row and scalar loops)
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = pointer to current row of A (row i), advanced by 8*n per row
#   r10 = row index i
#   r11 = column index j
#   rax = n & ~3       (number of columns handled by the vector loop)
#   rbx = 8*n          (row stride in bytes; callee-saved, saved/restored)
#   ymm2 = running dot product of row i with y_1 (vector part)
#   xmm6 = running dot product of row i with y_1 (scalar tail part)
#          -- kept separate so that the AVX "write xmm zeroes ymm upper
#          half" rule never destroys the partial sums in ymm2 lanes 2,3
#   ymm3 = y_2[i] broadcast to all lanes
#   ymm4, ymm5, xmm4, xmm5 = temporaries
mvt:
    push    %rbx
    mov     %rdi, %rax
    and     $-4, %rax                   # rax = n & ~3 (vectorized columns)
    mov     %rdi, %rbx
    shlq    $3, %rbx                    # rbx = 8*n (row stride in bytes)
    xorl    %r10d, %r10d                # i = 0

.Lrow_loop:
    cmp     %rdi, %r10                  # i < n ?
    jae     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2         # clear vector accumulator
    vxorpd  %xmm6, %xmm6, %xmm6         # clear scalar accumulator
    vbroadcastsd (%r8,%r10,8), %ymm3  # ymm3 = y_2[i] in all lanes

    # ---- vector part: columns 0 .. n&~3, 4 at a time ----
    xorl    %r11d, %r11d                # j = 0
    cmp     %rax, %r11
    jae     .Lscalar_part
.Lvec_loop:
    vmovupd (%r9,%r11,8), %ymm4       # ymm4 = A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5 # ymm5 = A[i][j..j+3] * y_1[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2        # accumulate dot product for x1[i]
    vmulpd  %ymm3, %ymm4, %ymm5        # ymm5 = A[i][j..j+3] * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5# x2[j..j+3] += ...
    vmovupd %ymm5, (%rdx,%r11,8)
    addq    $4, %r11
    cmp     %rax, %r11
    jb      .Lvec_loop

    # ---- scalar part: remaining tail columns (j from n&~3 to n-1) ----
.Lscalar_part:
    cmp     %rdi, %r11                  # j < n ?
    jae     .Lreduce
.Lscal_loop:
    vmovsd  (%r9,%r11,8), %xmm4       # xmm4 = A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5 # xmm5 = A[i][j] * y_1[j]
    vaddsd  %xmm5, %xmm6, %xmm6        # accumulate tail dot product (xmm6 only!)
    vmulsd  %xmm3, %xmm4, %xmm5        # xmm5 = A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5# x2[j] += ...
    vmovsd  %xmm5, (%rdx,%r11,8)
    incq    %r11
    cmp     %rdi, %r11
    jb      .Lscal_loop

    # ---- reduce 4-lane accumulator to scalar sum ----
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4     # xmm4 = lanes 2,3
    vaddpd  %xmm4, %xmm2, %xmm2        # lanes 0,1 = s0+s2, s1+s3
    vhaddpd %xmm2, %xmm2, %xmm2        # lane 0 = total vector-part sum
    vaddsd  %xmm6, %xmm2, %xmm2        # add the scalar-tail sum
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm5# x1[i] += total sum
    vmovsd  %xmm5, (%rsi,%r10,8)

    addq    %rbx, %r9                  # advance row pointer by 8*n bytes
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %rbx
    ret

    .size   mvt, . - mvt
