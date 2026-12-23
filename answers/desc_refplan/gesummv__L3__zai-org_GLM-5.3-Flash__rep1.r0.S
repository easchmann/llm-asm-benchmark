# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
# tmp[i] receives the (unscaled) A row dot product as a scratch artifact.

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    # System V inputs:
    #   rdi  = n
    #   xmm0 = alpha, xmm1 = beta
    #   rsi  = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # Register use inside:
    #   rdi = n (unchanged)
    #   rax = row counter (counts down from n)
    #   r10 = vector limit (n & -4) / stride scratch at row end
    #   r11 = column index j
    #   rsi/rdx = current rows of A/B (advance by 8*n bytes per row)
    #   rcx = &tmp[i], r9 = &y[i] (advance by 8 per row)
    #   ymm2/ymm3 = partial sums for A/B rows, ymm4/ymm5 = temps
    mov     %rdi, %rax              # row counter = n
    mov     %rdi, %r10
    and     $-4, %r10               # vector limit j_max = n & -4

.Lrow:
    vxorps  %ymm2, %ymm2, %ymm2     # accumulator for A row
    vxorps  %ymm3, %ymm3, %ymm3     # accumulator for B row
    xor     %r11, %r11              # j = 0

.Lvec:
    cmp     %r10, %r11              # j < (n & -4)?
    jae     .Lreduce
    vmovups (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmulpd  (%rsi,%r11,8), %ymm4, %ymm5   # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm5   # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $4, %r11
    jmp     .Lvec

.Lreduce:
    # horizontally reduce ymm2 -> xmm2 (A row partial)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    movhlps %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # horizontally reduce ymm3 -> xmm3 (B row partial)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    movhlps %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.Ltail:
    cmp     %rdi, %r11              # j < n?
    jae     .Lstore
    vmovsd  (%rsi,%r11,8), %xmm4    # A[i][j]
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4    # * x[j]
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5    # B[i][j]
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5    # * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3
    inc     %r11
    jmp     .Ltail

.Lstore:
    add     $8, %rcx
    vmovsd  %xmm2, -8(%rcx)         # tmp[i] = A-sum (scratch)

    vmulsd  %xmm2, %xmm0, %xmm4     # alpha * A-sum
    vmulsd  %xmm3, %xmm1, %xmm5     # beta  * B-sum
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)            # y[i] = alpha * A-sum + beta * B-sum
    add     $8, %r9

    # advance A and B row pointers by 8*n bytes
    mov     %rdi, %r10
    shl     $3, %r10
    add     %r10, %rsi
    add     %r10, %rdx
    # restore vector limit for next row
    mov     %rdi, %r10
    and     $-4, %r10

    dec     %rax
    jnz     .Lrow

    vzeroupper
    ret

    .size   gesummv, . - gesummv
