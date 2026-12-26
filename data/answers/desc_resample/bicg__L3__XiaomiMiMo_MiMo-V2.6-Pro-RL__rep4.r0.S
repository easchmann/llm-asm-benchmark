# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r);
#
# A is n x m, row-major: A[i*m + j]
#
#   s[j] = sum_i A[i*m + j] * r[i]        0 <= j < m
#   q[i] = sum_j A[i*m + j] * p[j]        0 <= i < n
#
# System V AMD64 ABI:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Register usage inside the row loop:
#   rdi  m              (row stride of A, in doubles)
#   rsi  rows left
#   rdx  pointer to the beginning of the current row of A
#   rcx  s              (base, constant)
#   r8   write pointer into q
#   r9   p              (base, constant)
#   r10  read pointer into r
#   r11  byte offset inside the current row
#   rax  chunk counter / tail counter
#   ymm7 r[i] splattered over four doubles
#   ymm4/ymm5  dot product accumulators for q[i]
#   xmm6 scalar accumulator for the tail part of q[i]
#
    .text
    .p2align 5
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10               # r

    # s is an output only array, its contents are undefined, so it has to be
    # cleared before everything is accumulated into it below.
    movq    %rcx, %rax                  # write pointer
    movq    %rdi, %r11                  # elements left
    vxorpd  %ymm0, %ymm0, %ymm0
    cmpq    $4, %r11
    jb      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lzero_vec
.Lzero_tail:
    testq   %r11, %r11
    jz      .Lrow
.Lzero_scalar:
    movq    $0, (%rax)
    addq    $8, %rax
    decq    %r11
    jne     .Lzero_scalar

    # ------------------------------------------------------------------
    # row loop: processes one row of A per iteration
    # ------------------------------------------------------------------
.Lrow:
    vbroadcastsd (%r10), %ymm7          # ymm7 = [r_i r_i r_i r_i]
    vxorpd  %ymm4, %ymm4, %ymm4         # q accumulator (first stream)
    vxorpd  %ymm5, %ymm5, %ymm5         # q accumulator (second stream)
    vxorpd  %xmm6, %xmm6, %xmm6         # q accumulator (scalar tail)
    xorq    %r11, %r11                  # byte offset inside the row

    movq    %rdi, %rax                  # number of 4-double chunks
    shrq    $2, %rax
    cmpq    $2, %rax
    jb      .Lvec1                      # fewer than 2 chunks

    .p2align 4
.Lvec2:
    # chunk 0
    vmovupd (%rdx,%r11), %ymm0          # A[i*m + j .. j+3]
    vmovupd (%r9,%r11),  %ymm1          # p[j .. j+3]
    vmovupd (%rcx,%r11), %ymm2          # s[j .. j+3]
    vmulpd  %ymm7, %ymm0, %ymm3         # A * r_i
    vaddpd  %ymm2, %ymm3, %ymm3         # + s
    vmovupd %ymm3, (%rcx,%r11)          # s[j .. j+3] =
    vmulpd  %ymm1, %ymm0, %ymm0         # A * p
    vaddpd  %ymm0, %ymm4, %ymm4         # q +=  (first stream)

    # chunk 1
    vmovupd 32(%rdx,%r11), %ymm0
    vmovupd 32(%r9,%r11),  %ymm1
    vmovupd 32(%rcx,%r11), %ymm2
    vmulpd  %ymm7, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rcx,%r11)
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm5, %ymm5         # second stream (independent chain)

    addq    $64, %r11
    subq    $2, %rax
    cmpq    $2, %rax
    jae     .Lvec2

.Lvec1:
    # at most one 32 byte chunk is left here
    testq   %rax, %rax
    jz      .Ltail
    vmovupd (%rdx,%r11), %ymm0
    vmovupd (%r9,%r11),  %ymm1
    vmovupd (%rcx,%r11), %ymm2
    vmulpd  %ymm7, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r11)
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $32, %r11                   # r11 = start of the scalar tail

.Ltail:
    # at most three elements, r11 is the byte offset of the first tail element
    movq    %rdi, %rax
    andq    $3, %rax
    jz      .Lsum

    .p2align 4
.Ltailloop:
    vmovsd  (%rdx,%r11), %xmm0          # a = A[i*m + j]
    vmovsd  (%r9,%r11),  %xmm1          # p[j]
    vmulsd  %xmm1, %xmm0, %xmm1         # a * p[j]
    vaddsd  %xmm1, %xmm6, %xmm6         # q tail accumulator
    vmulsd  %xmm7, %xmm0, %xmm1         # a * r_i
    vaddsd  (%rcx,%r11), %xmm1, %xmm1   # + s[j]
    vmovsd  %xmm1, (%rcx,%r11)          # s[j] =
    addq    $8, %r11
    decq    %rax
    jne     .Ltailloop

.Lsum:
    # horizontal sum of the accumulators -> q[i]
    vaddpd  %ymm5, %ymm4, %ymm4         # merge the two vector streams
    vextractf128 $1, %ymm4, %xmm1       # high half
    vaddpd  %xmm1, %xmm4, %xmm4         # now two lane sums
    vhaddpd %xmm4, %xmm4, %xmm4         # lane 0 = total vector part
    vaddsd  %xmm6, %xmm4, %xmm4         # add the tail contributions
    vmovsd  %xmm4, (%r8)                # q[i]

    addq    $8, %r10                    # next r[i]
    addq    $8, %r8                     # q[i] -> q[i+1]
    leaq    (%rdx,%rdi,8), %rdx         # A += m doubles (next row)
    decq    %rsi
    jne     .Lrow

    vzeroupper
    ret
    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
