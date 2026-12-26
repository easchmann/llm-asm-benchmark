# -----------------------------------------------------------------------------
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# A is n x m, row-major: A[i*m + j].
#   s[0..m-1] <- 0
#   for i in 0..n-1:
#       q[i]   <- sum_j A[i][j] * p[j]
#       s[j]  += r[i] * A[i][j]           (for all j)
#
# Per row the two loops are fused: each 4-wide block of A[i][j] is loaded once
# and used for both the dot product (q) and the scaled update of s.
# A/p/s are walked with moving pointers; q[i] is accumulated in 4 lanes over
# the vector part (multiples of 4 columns) plus a scalar accumulator for the
# tail columns; both are combined at row end.
#
# Note: r[i] must be broadcast with vbroadcastsd (m64 -> all 4 lanes).
# vmovddup with a ymm destination would be encoded as a 256-bit load and give
# {mem0, mem0, mem2, mem2}, i.e. wrong values in lanes 2 and 3.
#
# Register assignment:
#   rbx = m      r12 = rows left (n)   r13 = s base   r14 = p base   r15 = q
#   r10 = A (row advancing)   rsi = r (element advancing)
#   rdx/r8/r9 = moving A/p/s cursors within a row, rcx = loop counter
#   ymm0 = r[i] broadcast, ymm1 = q vector accumulator, xmm6 = q tail acc.
#
# System V AMD64:  rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p, 7th arg (r) at
# 16(%rbp) after the pushed frame pointer.
# -----------------------------------------------------------------------------
    .text
    .p2align 4
    .globl  bicg
    .type   bicg, @function

bicg:
    push    %rbp
    mov     %rsp, %rbp              # frame so the 7th arg (r) is reachable
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = m
    mov     %rsi, %r12              # r12 = n (row countdown)
    mov     %rcx, %r13              # r13 = s
    mov     %r9,  %r14              # r14 = p
    mov     %r8,  %r15              # r15 = q

    # ------------------------- s[0 .. m-1] = 0 ---------------------------
    vxorpd  %ymm2, %ymm2, %ymm2
    mov     %rbx, %rcx
    shr     $2, %rcx                # number of 4-double groups
    mov     %r13, %r11              # moving pointer over s
    test    %rcx, %rcx
    jz      .Lzero_tail
    .p2align 4
.Lzero_vec:
    vmovupd %ymm2, (%r11)
    add     $32, %r11
    dec     %rcx
    jnz     .Lzero_vec
.Lzero_tail:
    mov     %rbx, %rax
    and     $3, %rax                # m % 4 elements left over
    jz      .Lzero_done
.Lzero_rest:
    movq    $0, (%r11)
    add     $8, %r11
    dec     %rax
    jnz     .Lzero_rest
.Lzero_done:

    mov     %rdx, %r10              # r10 = A (base of current row)
    mov     16(%rbp), %rsi          # rsi = r (7th argument)

    # ------------------------- loop over the rows ------------------------
    .p2align 4
.Lrow_loop:
    vbroadcastsd (%rsi), %ymm0      # ymm0 = r[i] in all four lanes
    vxorpd  %ymm1, %ymm1, %ymm1     # q[i] vector accumulator = 0
    vxorpd  %xmm6, %xmm6, %xmm6     # q[i] scalar accumulator (tail) = 0
    mov     %r10, %rdx              # moving pointer: A[i][j]
    mov     %r14, %r8               # moving pointer: p[j]
    mov     %r13, %r9               # moving pointer: s[j]
    mov     %rbx, %rcx
    shr     $2, %rcx                # 4 columns per iteration
    jz      .Lrow_tail

    .p2align 4
.Linner:
    vmovupd (%rdx), %ymm3           # A[i][j .. j+3]
    vmovupd (%r8),  %ymm2           # p[j .. j+3]
    vmulpd  %ymm3, %ymm2, %ymm4     # A * p
    vaddpd  %ymm4, %ymm1, %ymm1     # qacc += A*p
    vmulpd  %ymm3, %ymm0, %ymm4     # r[i] * A
    vaddpd  (%r9), %ymm4, %ymm4     # + s[j .. j+3]
    vmovupd %ymm4, (%r9)            # s[j .. j+3] updated
    add     $32, %rdx
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .Linner

.Lrow_tail:
    mov     %rbx, %rcx
    and     $3, %rcx                # remaining columns
    jz      .Lrow_end
    # here rdx/r8/r9 already point at A[i][k], p[k], s[k] with k = m & ~3
    .p2align 4
.Ltail:
    vmovsd  (%rdx), %xmm3           # a = A[i][j]
    vmulsd  (%r8), %xmm3, %xmm2     # a * p[j]
    vaddsd  %xmm2, %xmm6, %xmm6     # scalar q acc += a*p[j]
    vmulsd  %xmm3, %xmm0, %xmm2     # r[i] * a        (lane 0 of ymm0 = r[i])
    vaddsd  (%r9), %xmm2, %xmm2     # + s[j]
    vmovsd  %xmm2, (%r9)            # s[j] updated
    add     $8, %rdx
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jnz     .Ltail

.Lrow_end:
    # q[i] = horizontal sum of the vector accumulator + scalar tail part
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [l2, l3]
    vaddpd   %xmm2, %xmm1, %xmm1    # xmm1 = [l0+l2, l1+l3]
    vunpckhpd %xmm1, %xmm1, %xmm2   # xmm2 = [l1+l3, l1+l3]
    vaddsd   %xmm2, %xmm1, %xmm1    # low lane = l0+l1+l2+l3
    vaddsd   %xmm6, %xmm1, %xmm1    # add the scalar (tail) part
    vmovsd   %xmm1, (%r15)          # store q[i]
    add     $8, %r15

    lea     (%r10,%rbx,8), %r10     # A += m  (point at next row)
    add     $8, %rsi                # next element of r
    dec     %r12
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   bicg, . - bicg

    .section .note.GNU-stack,"",@progbits
