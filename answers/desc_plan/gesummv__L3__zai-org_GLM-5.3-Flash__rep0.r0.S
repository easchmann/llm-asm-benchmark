# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# Computes y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
# in a single pass over the rows; tmp is not needed and is ignored.

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rbx = row stride in bytes = 8*n
    movq  %rdi, %rbx
    shlq  $3, %rbx

    movq  %rdi, %r15              # outer loop counter (rows)
    movq  %rsi, %r12              # current A row base
    movq  %rdx, %r13              # current B row base
    movq  %r9,  %r14              # current y element pointer

    # r10 = tail byte count  = (n & 3) * 8
    movq  %rdi, %r10
    andq  $3, %r10
    shlq  $3, %r10

    # r11 = vector byte limit = (n & ~3) * 8
    movq  %rdi, %r11
    andq  $-4, %r11
    shlq  $3, %r11

    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta in all lanes

.Lrow_loop:
    vxorpd %ymm2, %ymm2, %ymm2    # accA
    vxorpd %ymm3, %ymm3, %ymm3    # accB

    # ---- scalar tail: j = 0 .. (n & 3)-1 ----
    xorl  %esi, %esi
.Ltail_loop:
    cmpq  %r10, %rsi
    jae   .Ltail_done
    vmovsd (%r12,%rsi), %xmm4     # A[i][j]
    vmovsd (%r8,%rsi),  %xmm6     # x[j]
    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd (%r13,%rsi), %xmm4     # B[i][j]
    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    addq  $8, %rsi
    jmp   .Ltail_loop
.Ltail_done:

    # ---- vector loop: j = n&3 .. n-1, 4 doubles per iteration ----
    movq  %r10, %rax
.Lvec_loop:
    cmpq  %r11, %rax
    jae   .Lvec_done
    vmovupd (%r8,%rax),  %ymm6    # x[j..j+3]
    vmovupd (%r12,%rax), %ymm4    # A row chunk
    vmulpd %ymm6, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd (%r13,%rax), %ymm5    # B row chunk
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3
    addq  $32, %rax
    jmp   .Lvec_loop
.Lvec_done:

    # ---- horizontal reduction of accA ----
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4   # lanes: (a0+a2, a1+a3)
    vhaddpd %xmm4, %xmm4, %xmm4   # both lanes = a0+a1+a2+a3

    # ---- horizontal reduction of accB ----
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm3, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    # ---- scaling and store: y[i] = alpha*accA + beta*accB ----
    vmulsd %xmm4, %xmm0, %xmm4
    vmulsd %xmm5, %xmm1, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14)

    addq  %rbx, %r12              # advance A row base
    addq  %rbx, %r13              # advance B row base
    addq  $8, %r14                # advance y pointer
    decq  %r15
    jne   .Lrow_loop

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size gesummv, .-gesummv
