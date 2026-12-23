# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes y[i] = alpha * sum_j A[i*n+j]*x[j] + beta * sum_j B[i*n+j]*x[j]
#
# System V AMD64:  n=rdi  alpha=xmm0  beta=xmm1  A=rsi  B=rdx
#                  tmp=rcx  x=r8  y=r9
#
# Uses AVX (no FMA3 required): vector multiply-accumulate as mul+add.
# Per row: two dot products reduced horizontally, combined, stored to y.

    .text
    .globl  gesummv
    .type   gesummv, @function

# Register usage:
#   rbx = n
#   rbp = outer row counter
#   r12 = x
#   r13 = y (current output element)
#   r14 = current row pointer of A
#   r15 = current row pointer of B
#   rax = byte offset within a row
#   rcx = block / tail element counter
#   ymm0 = broadcast alpha, ymm1 = broadcast beta
#   ymm2 = accumulator for A-part, ymm3 = accumulator for B-part

gesummv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx                  # rbx = n
    vbroadcastsd %xmm0, %ymm0           # ymm0 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm1           # ymm1 = beta  (all lanes)
    mov     %r8,  %r12                  # r12 = x
    mov     %r9,  %r13                  # r13 = y
    mov     %rsi, %r14                  # r14 = A (row 0)
    mov     %rdx, %r15                  # r15 = B (row 0)
    mov     %rdi, %rbp                  # rbp = row counter

.Lrow_loop:
    # ---- initialize accumulators ----
    vpxor   %ymm2, %ymm2, %ymm2         # accA = 0
    vmovapd %ymm2, %ymm3                # accB = 0
    xor     %eax, %eax                  # byte offset = 0

    # ---- vector body: 4 doubles per iteration ----
    mov     %rbx, %rcx
    shr     $2, %rcx                    # number of 4-element blocks
    test    %rcx, %rcx
    jz      .Ltail

.Lvec_loop:
    vmovupd (%r12,%rax), %ymm4          # x[j..j+3]
    vmulpd  (%r14,%rax), %ymm4, %ymm5   # x * A-row
    vmulpd  (%r15,%rax), %ymm4, %ymm6   # x * B-row
    vaddpd  %ymm5, %ymm2, %ymm2         # accA += x*A
    vaddpd  %ymm6, %ymm3, %ymm3         # accB += x*B
    add     $32, %rax
    dec     %rcx
    jnz     .Lvec_loop

.Ltail:
    # ---- scalar remainder: up to 3 elements ----
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .Lreduce

.Lsca_loop:
    vmovsd  (%r12,%rax), %xmm4          # x[j]
    vmulsd  (%r14,%rax), %xmm4, %xmm5   # x[j]*A[j]
    vmulsd  (%r15,%rax), %xmm4, %xmm6   # x[j]*B[j]
    vaddsd  %xmm5, %xmm2, %xmm2         # accA += (VEX.128 keeps ymm upper bits)
    vaddsd  %xmm6, %xmm3, %xmm3
    add     $8, %rax
    dec     %rcx
    jnz     .Lsca_loop

.Lreduce:
    # ---- horizontal reduction of ymm2 (accA) and ymm3 (accB) ----
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2         # [s0+s2, s1+s3]
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm2, %xmm2, %xmm2         # both lanes = sumA
    vhaddpd %xmm3, %xmm3, %xmm3         # both lanes = sumB

    # ---- y[i] = alpha*sumA + beta*sumB ----
    vmulpd  %xmm0, %xmm2, %xmm2         # alpha*sumA
    vmulpd  %xmm1, %xmm3, %xmm3         # beta*sumB
    vaddpd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13)               # store y[i]

    # ---- advance to next row ----
    lea     (%r14,%rbx,8), %r14         # A row += n
    lea     (%r15,%rbx,8), %r15         # B row += n
    add     $8, %r13                    # y++
    dec     %rbp
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gesummv, .-gesummv
