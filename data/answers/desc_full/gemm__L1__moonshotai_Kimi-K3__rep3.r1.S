    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Register use inside:
#   r10 = i
#   r11 = pointer to C row i         (C + i*nj)
#   r12 = pointer to A row i         (A + i*nk)
#   rbx = k
#   r15 = pointer to B row k         (B + k*nj)
#   r13 = j
#   r14 = nj rounded down to multiple of 4
#   ymm4 = alpha broadcast, ymm5 = beta broadcast
#
# NOTE: xmm0/xmm1 (the incoming scalar args) get clobbered by the inner
# loops, so all later uses of alpha/beta must come from ymm4/ymm5.

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm4          # alpha in all 4 lanes
    vbroadcastsd %xmm1, %ymm5          # beta  in all 4 lanes

    movq    %rsi, %r14
    andq    $-4, %r14                  # r14 = nj & ~3 (vector loop bound)

    xorq    %r10, %r10                 # i = 0
    movq    %rcx, %r11                 # row pointer for C
    movq    %r8,  %r12                 # row pointer for A

.Li_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    # ---- C[i][j] = beta * C[i][j] for all j ----
    xorq    %r13, %r13                 # j = 0
.Lscale_v:                             # vector part, 4 doubles per step
    cmpq    %r14, %r13
    jge     .Lscale_s
    vmovupd (%r11,%r13,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)
    addq    $4, %r13
    jmp     .Lscale_v
.Lscale_s:                             # scalar remainder
    cmpq    %rsi, %r13
    jge     .Lk_init
    vmovsd  (%r11,%r13,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0        # beta is in lane 0 of ymm5
    vmovsd  %xmm0, (%r11,%r13,8)
    incq    %r13
    jmp     .Lscale_s

    # ---- for k: C[i][j] += alpha*A[i][k] * B[k][j] for all j ----
.Lk_init:
    xorq    %rbx, %rbx                 # k = 0
    movq    %r9, %r15                  # row pointer for B
.Lk_loop:
    cmpq    %rdx, %rbx
    jge     .Lnext_i

    vbroadcastsd (%r12,%rbx,8), %ymm0  # A[i][k] in all lanes
    vmulpd  %ymm4, %ymm0, %ymm0        # t = alpha * A[i][k] in all lanes

    xorq    %r13, %r13                 # j = 0
.Linner_v:                             # vector part
    cmpq    %r14, %r13
    jge     .Linner_s
    vmovupd (%r15,%r13,8), %ymm1       # B[k][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1        # t * B[...]
    vaddpd  (%r11,%r13,8), %ymm1, %ymm1# + C[i][j..j+3]
    vmovupd %ymm1, (%r11,%r13,8)
    addq    $4, %r13
    jmp     .Linner_v
.Linner_s:                             # scalar remainder
    cmpq    %rsi, %r13
    jge     .Lnext_k
    vmovsd  (%r15,%r13,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1        # t is in lane 0 of ymm0
    vaddsd  (%r11,%r13,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%r13,8)
    incq    %r13
    jmp     .Linner_s

.Lnext_k:
    incq    %rbx
    leaq    (%r15,%rsi,8), %r15        # B row pointer += nj
    jmp     .Lk_loop

.Lnext_i:
    incq    %r10
    leaq    (%r11,%rsi,8), %r11        # C row pointer += nj
    leaq    (%r12,%rdx,8), %r12        # A row pointer += nk
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
