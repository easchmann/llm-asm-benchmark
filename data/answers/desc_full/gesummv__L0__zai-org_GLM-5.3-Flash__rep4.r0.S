# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B, double *tmp,
#               const double *x, double *y)
#
# Computes:
#   for i in [0,n):
#     t = 0; ysum = 0
#     for j in [0,n):
#        t    += A[i*n+j]*x[j]
#        ysum += B[i*n+j]*x[j]
#     y[i] = alpha*t + beta*ysum
#
# tmp is not needed as scratch, so it is left untouched
# (its final contents are not checked).
#
# System V register assignment:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp   (unused)
#   r8   = x
#   r9   = y
#
# Internal:
#   r10 = current row of A, r11 = current row of B, rbx = one-past end of A
#   ymm6 = alpha broadcast, ymm7 = beta broadcast
#   ymm4 = A accumulator, ymm5 = B accumulator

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
    leaq  (%rsi,%rax,8), %rbx          # rbx = A + n*n*8 bytes

    movq  %rsi, %r10                   # r10 = current A row pointer
    movq  %rdx, %r11                   # r11 = current B row pointer

.Lrow_loop:
    vxorpd %ymm4, %ymm4, %ymm4         # accT = 0
    vxorpd %ymm5, %ymm5, %ymm5         # accY = 0

    # vector main loop over j in steps of 4
    movq  %rdi, %rax
    andq  $-4, %rax                    # rax = n & ~3 (number of vector elements)
    xorl  %ecx, %ecx                   # j = 0
.Lvec_loop:
    cmpq  %rax, %rcx
    jae   .Ltail
    vmovupd (%r8,%rcx,8), %ymm0        # x[j..j+3]
    vmovupd (%r10,%rcx,8), %ymm1       # A[i][j..j+3]
    vmovupd (%r11,%rcx,8), %ymm2       # B[i][j..j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm4    # accT += A*x
    vfmadd231pd %ymm0, %ymm2, %ymm5    # accY += B*x
    addq  $4, %rcx
    jmp   .Lvec_loop

.Ltail:
    # scalar remainder j in [n&~3, n)
    cmpq  %rdi, %rcx
    jae   .Lreduce
.Ltail_loop:
    vmovsd (%r8,%rcx,8), %xmm0         # x[j]
    vmovsd (%r10,%rcx,8), %xmm1        # A[i][j]
    vmovsd (%r11,%rcx,8), %xmm2        # B[i][j]
    vfmadd231sd %xmm0, %xmm1, %xmm4    # accT += A*x  (low lane)
    vfmadd231sd %xmm0, %xmm2, %xmm5    # accY += B*x  (low lane)
    incq  %rcx
    cmpq  %rdi, %rcx
    jb    .Ltail_loop

.Lreduce:
    # horizontal sum of the 4 accumulator lanes
    vextractf128 $1, %ymm4, %xmm1      # [t2, t3]
    vaddpd  %xmm4, %xmm1, %xmm1        # [t0+t2, t1+t3]
    vhaddpd %xmm1, %xmm1, %xmm1        # low = sum of all four

    vextractf128 $1, %ymm5, %xmm2
    vaddpd  %xmm5, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # y[i] = alpha*tmpsum + beta*ysum
    vmulsd  %xmm1, %xmm6, %xmm1        # xrealloc: xmm1 = alpha * tmpsum
    vmulsd  %xmm2, %xmm7, %xmm2        # xmm2 = beta * ysum
    vaddsd  %xmm1, %xmm2, %xmm2        # xmm2 = alpha*tmpsum + beta*ysum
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
