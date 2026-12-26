# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B, double *tmp,
#               const double *x, double *y)
#
#   for i in [0,n):
#     t = 0; ysum = 0
#     for j in [0,n):  t += A[i*n+j]*x[j]; ysum += B[i*n+j]*x[j]
#     y[i] = alpha*t + beta*ysum
#
# System V register assignment:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp   (unused; tmp contents not checked)
#   r8   = x
#   r9   = y
#
# Internal:
#   r10 = current A row, r11 = current B row, rbx = one-past end of A
#   ymm6 = alpha_bcast, ymm7 = beta_bcast
#   ymm4 = A accumulator, ymm5 = B accumulator (4 lanes each)
#   xmm3 = scalar tail accumulator (tmp), xmm4 reused as scalar tail acc (y)
#
# Note: VEX-encoded *sd* scalar FP ops zero bits 128..255 of their
# destination register, so the tail loop must NOT accumulate directly
# into the ymm accumulators (that would destroy their upper lanes).
# The partial lane sums are folded into xmm1/xmm2 first, and the tail
# accumulates separately into xmm3/xmm4.

    .text
    .globl gesummv
    .type  gesummv, @function
gesummv:
    pushq %rbx

    vbroadcastsd %xmm0, %ymm6          # alpha in all lanes
    vbroadcastsd %xmm1, %ymm7          # beta in all lanes

    # rbx = A + n*n*8  (one past the last row of A)
    movq  %rdi, %rax
    imulq %rdi, %rax                   # rax = n*n
    leaq  (%rsi,%rax,8), %rbx

    movq  %rsi, %r10                   # r10 = current A row pointer
    movq  %rdx, %r11                   # r11 = current B row pointer

.Lrow_loop:
    vxorpd %ymm4, %ymm4, %ymm4         # accT = 0 (4 lanes)
    vxorpd %ymm5, %ymm5, %ymm5         # accY = 0 (4 lanes)

    # vector main loop over j in steps of 4
    movq  %rdi, %rax
    andq  $-4, %rax                    # rax = n & ~3
    xorl  %ecx, %ecx                   # j = 0
.Lvec_loop:
    cmpq  %rax, %rcx
    jae   .Lcol_tail
    vmovupd (%r8,%rcx,8), %ymm0        # x[j..j+3]
    vmovupd (%r10,%rcx,8), %ymm1       # A[i][j..j+3]
    vmovupd (%r11,%rcx,8), %ymm2       # B[i][j..j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm4    # accT += A*x
    vfmadd231pd %ymm0, %ymm2, %ymm5    # accY += B*x
    addq  $4, %rcx
    jmp   .Lvec_loop

.Lcol_tail:
    # fold the 4 lanes: xmm1 = t0+t1+t2+t3
    vextractf128 $1, %ymm4, %xmm1      # [t2, t3]
    vaddpd  %xmm1, %xmm4, %xmm1        # [t0+t2, t1+t3]
    vhaddpd %xmm1, %xmm1, %xmm1        # low lane = total tmp sum

    # xmm2 = y0+y1+y2+y3
    vextractf128 $1, %ymm5, %xmm2
    vaddpd  %xmm2, %xmm5, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2        # low lane = total B-part sum

    # separate scalar accumulators for the remainder
    vxorpd %xmm3, %xmm3, %xmm3         # tail accT = 0
    vxorpd %xmm4, %xmm4, %xmm4         # tail accY = 0

    cmpq  %rdi, %rcx
    jae   .Lcombine
.Ltail_loop:
    vmovsd (%r8,%rcx,8), %xmm0         # x[j]
    vfmadd231sd (%r10,%rcx,8), %xmm0, %xmm3   # accT += x[j]*A[i][j]
    vfmadd231sd (%r11,%rcx,8), %xmm0, %xmm4   # accY += x[j]*B[i][j]
    incq  %rcx
    cmpq  %rdi, %rcx
    jb    .Ltail_loop

.Lcombine:
    vaddsd  %xmm3, %xmm1, %xmm1        # tsum  += tail accT
    vaddsd  %xmm4, %xmm2, %xmm2        # ysum  += tail accY
    vmulsd  %xmm1, %xmm6, %xmm1        # xmm1 = alpha * tsum
    vmulsd  %xmm2, %xmm7, %xmm2        # xmm2 = beta * ysum
    vaddsd  %xmm1, %xmm2, %xmm2        # xmm2 = alpha*tsum + beta*ysum
    vmovsd  %xmm2, (%r9)               # y[i]

    # advance row pointers by n*8 bytes; y pointer by 8 bytes
    movq  %rdi, %rax
    shlq  $3, %rax
    addq  %rax, %r10
    addq  %rax, %r11
    addq  $8, %r9

    cmpq  %rbx, %r10
    jb    .Lrow_loop

    vzeroupper
    popq  %rbx
    ret

    .size gesummv, .-gesummv
