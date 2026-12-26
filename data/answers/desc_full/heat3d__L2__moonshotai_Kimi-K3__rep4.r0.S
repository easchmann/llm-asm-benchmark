# heat3d.S -- 3-D heat equation stencil (7-point), x86-64, System V ABI
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use:
#   r15 = tsteps counter        r12 = n
#   r13 = A                     r14 = B
#   r9  = 8*n*n (i stride)      r11 = -8*n*n
#   r8  = 8*n   (j stride)      r10 = -8*n
#   rsi = src cursor (points at src[i][j][k], the "center")
#   rdi = dst cursor
#   rbx = i counter, rbp = j counter, rcx/rdx = k counters
#   ymm14 = 0.125 x4, ymm15 = 0.25 x4
#   0(%rsp) = number of 4-wide vector iterations in k
#   8(%rsp) = number of scalar remainder iterations in k
#
# Update computed per point:
#   dst = 0.25*center + 0.125*(sum of the 6 neighbors)
# which equals center + 0.125*(D_i + D_j + D_k).

    .text

.macro STENCIL_PASS src, dst
    leaq    8(\src,%r9,1), %rsi         # base + 8*n*n + 8
    addq    %r8, %rsi                   # rsi = &src[1][1][1]
    leaq    8(\dst,%r9,1), %rdi
    addq    %r8, %rdi                   # rdi = &dst[1][1][1]
    movq    %r12, %rbx
    subq    $2, %rbx                    # i = 1 .. n-2
1:
    movq    %r12, %rbp
    subq    $2, %rbp                    # j = 1 .. n-2
2:
    movq    (%rsp), %rcx                # vector trip count
    testq   %rcx, %rcx
    jz      4f
3:                                      # 4 doubles per iteration along k
    vmovupd (%rsi), %ymm0               # A[i][j][k]
    vmovupd (%rsi,%r9,1), %ymm1         # A[i+1][j][k]
    vaddpd  (%rsi,%r11,1), %ymm1, %ymm1 # + A[i-1][j][k]
    vaddpd  (%rsi,%r8,1), %ymm1, %ymm1  # + A[i][j+1][k]
    vaddpd  (%rsi,%r10,1), %ymm1, %ymm1 # + A[i][j-1][k]
    vaddpd  8(%rsi), %ymm1, %ymm1       # + A[i][j][k+1]
    vaddpd  -8(%rsi), %ymm1, %ymm1      # + A[i][j][k-1]
    vmulpd  %ymm14, %ymm1, %ymm1        # 0.125 * neighbor sum
    vmulpd  %ymm15, %ymm0, %ymm0        # 0.25 * center
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $1, %rcx
    jnz     3b
4:
    movq    8(%rsp), %rdx               # remainder trip count (0..3)
    testq   %rdx, %rdx
    jz      6f
5:                                      # scalar tail along k
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rsi,%r9,1), %xmm1
    vaddsd  (%rsi,%r11,1), %xmm1, %xmm1
    vaddsd  (%rsi,%r8,1), %xmm1, %xmm1
    vaddsd  (%rsi,%r10,1), %xmm1, %xmm1
    vaddsd  8(%rsi), %xmm1, %xmm1
    vaddsd  -8(%rsi), %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    subq    $1, %rdx
    jnz     5b
6:
    addq    $16, %rsi                   # (i, j, n-1) -> (i, j+1, 1)
    addq    $16, %rdi
    subq    $1, %rbp
    jnz     2b
    leaq    (%rsi,%r8,2), %rsi          # (i, n-1, 1) -> (i+1, 1, 1)
    leaq    (%rdi,%r8,2), %rdi
    subq    $1, %rbx
    jnz     1b
.endm

    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, %r15                  # tsteps
    movq    %rsi, %r12                  # n
    movq    %rdx, %r13                  # A
    movq    %rcx, %r14                  # B

    movq    %r12, %rax
    imulq   %rax, %rax                  # n*n
    leaq    (,%r12,8), %r8              # 8*n
    leaq    (,%rax,8), %r9              # 8*n*n
    movq    %r8, %r10
    negq    %r10                        # -8*n
    movq    %r9, %r11
    negq    %r11                        # -8*n*n

    movq    %r12, %rax
    subq    $2, %rax                    # n-2 interior points per dimension
    movq    %rax, %rcx
    shrq    $2, %rcx
    movq    %rcx, (%rsp)                # vector iterations per row
    andq    $3, %rax
    movq    %rax, 8(%rsp)               # scalar remainder per row

    vbroadcastsd .LC0125(%rip), %ymm14  # 0.125
    vbroadcastsd .LC025(%rip), %ymm15   # 0.25

    testq   %r15, %r15
    jz      .Ldone
.Ltstep:
    STENCIL_PASS %r13, %r14             # B = A + 0.125*(D_i+D_j+D_k) A
    STENCIL_PASS %r14, %r13             # A = B + 0.125*(D_i+D_j+D_k) B
    subq    $1, %r15
    jnz     .Ltstep
.Ldone:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0125:
    .double 0.125
.LC025:
    .double 0.25
