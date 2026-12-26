# mm2: D = alpha * A * B * C + beta * D
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64 argument mapping:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B, C, D (see prologue: [rbp+16] = B, [rbp+24] = C, [rbp+32] = D)
#
# Strategy: two phases.
#   Phase 1: tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
#   Phase 2: D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
# Vectorized across columns (4-wide ymm, then 2-wide xmm, then scalar
# remainder), accumulating in registers across the k loop.  Only plain
# vmulpd/vaddpd (no FMA), so each element sees the same rounding as the
# naive C loop.  All loads/stores are unaligned-safe.

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

# =====================================================================
# Phase 1: tmp = alpha * A * B
#   r12 = current A row, r13 = current tmp row, r14 = B base
#   r11 = nj - 4, rbx = i, r10 = jb, rax = k, r15 = walking B element ptr
# =====================================================================
    mov     16(%rbp), %r14          # r14 = B
    mov     %r9, %r12               # r12 = &A[0][0]
    mov     %r8, %r13               # r13 = &tmp[0][0]
    lea     -4(%rsi), %r11          # r11 = nj - 4
    xor     %ebx, %ebx              # i = 0

.Lp1_i:
    cmp     %rdi, %rbx
    jge     .Lp1_done
    xor     %r10d, %r10d            # jb = 0

# ---- 4-wide column blocks ----
.Lp1_j4:
    cmp     %r11, %r10
    jg      .Lp1_j4_done            # exit when jb > nj-4
    vxorpd  %ymm4, %ymm4, %ymm4     # accumulator = 0
    lea     (%r14,%r10,8), %r15     # r15 = &B[0][jb]
    xor     %eax, %eax              # k = 0
.Lp1_k4:
    vmulsd  (%r12,%rax,8), %xmm0, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2             # splat to 4 lanes
    vmovupd (%r15), %ymm3                 # B[k][jb..jb+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    lea     (%r15,%rsi,8), %r15           # advance to B[k+1][jb]
    inc     %rax
    cmp     %rdx, %rax
    jl      .Lp1_k4
    vmovupd %ymm4, (%r13,%r10,8)          # tmp[i][jb..jb+3]
    add     $4, %r10
    jmp     .Lp1_j4
.Lp1_j4_done:

# ---- 2-wide remainder (if at least 2 columns left) ----
    lea     2(%r10), %rax
    cmp     %rsi, %rax
    jg      .Lp1_j2_done            # skip if jb+2 > nj
    vxorpd  %xmm4, %xmm4, %xmm4
    lea     (%r14,%r10,8), %r15
    xor     %eax, %eax
.Lp1_k2:
    vmulsd  (%r12,%rax,8), %xmm0, %xmm2   # alpha * A[i][k]
    vmovddup %xmm2, %xmm2                 # duplicate into both lanes
    vmovupd (%r15), %xmm3                 # B[k][jb..jb+1]
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm4, %xmm4
    lea     (%r15,%rsi,8), %r15
    inc     %rax
    cmp     %rdx, %rax
    jl      .Lp1_k2
    vmovupd %xmm4, (%r13,%r10,8)          # tmp[i][jb..jb+1]
    add     $2, %r10
.Lp1_j2_done:

# ---- 1-wide remainder (if one column left) ----
    cmp     %rsi, %r10
    jge     .Lp1_j1_done
    vxorpd  %xmm4, %xmm4, %xmm4
    lea     (%r14,%r10,8), %r15
    xor     %eax, %eax
.Lp1_k1:
    vmulsd  (%r12,%rax,8), %xmm0, %xmm2   # alpha * A[i][k]
    vmulsd  (%r15), %xmm2, %xmm3          # * B[k][jb]
    vaddsd  %xmm3, %xmm4, %xmm4
    lea     (%r15,%rsi,8), %r15
    inc     %rax
    cmp     %rdx, %rax
    jl      .Lp1_k1
    vmovsd  %xmm4, (%r13,%r10,8)          # tmp[i][jb]
.Lp1_j1_done:

    lea     (%r12,%rdx,8), %r12           # next A row   (+8*nk)
    lea     (%r13,%rsi,8), %r13           # next tmp row (+8*nj)
    inc     %rbx
    jmp     .Lp1_i
.Lp1_done:

# =====================================================================
# Phase 2: D = beta * D + tmp * C
#   r12 = current D row, r13 = current tmp row, r14 = C base
#   r11 = nl - 4, ymm1 = beta splat, rbx = i, r10 = jb, rax = k,
#   r15 = walking C element ptr
# =====================================================================
    mov     24(%rbp), %r14          # r14 = C
    mov     32(%rbp), %r12          # r12 = &D[0][0]
    mov     %r8, %r13               # r13 = &tmp[0][0]
    lea     -4(%rcx), %r11          # r11 = nl - 4
    vbroadcastsd %xmm1, %ymm1       # beta in all 4 lanes
    xor     %ebx, %ebx              # i = 0

.Lp2_i:
    cmp     %rdi, %rbx
    jge     .Lp2_done
    xor     %r10d, %r10d            # jb = 0

# ---- 4-wide column blocks ----
.Lp2_j4:
    cmp     %r11, %r10
    jg      .Lp2_j4_done            # exit when jb > nl-4
    vmovupd (%r12,%r10,8), %ymm4    # D[i][jb..jb+3]
    vmulpd  %ymm4, %ymm1, %ymm4     # beta * D block
    lea     (%r14,%r10,8), %r15     # r15 = &C[0][jb]
    xor     %eax, %eax              # k = 0
.Lp2_k4:
    vbroadcastsd (%r13,%rax,8), %ymm2   # splat tmp[i][k]
    vmovupd (%r15), %ymm3               # C[k][jb..jb+3]
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    lea     (%r15,%rcx,8), %r15         # advance to C[k+1][jb]
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lp2_k4
    vmovupd %ymm4, (%r12,%r10,8)        # store back D block
    add     $4, %r10
    jmp     .Lp2_j4
.Lp2_j4_done:

# ---- 2-wide remainder ----
    lea     2(%r10), %rax
    cmp     %rcx, %rax
    jg      .Lp2_j2_done            # skip if jb+2 > nl
    vmovupd (%r12,%r10,8), %xmm4
    vmulpd  %xmm4, %xmm1, %xmm4     # beta * D (2 lanes)
    lea     (%r14,%r10,8), %r15
    xor     %eax, %eax
.Lp2_k2:
    vmovddup (%r13,%rax,8), %xmm2   # tmp[i][k] into both lanes
    vmovupd (%r15), %xmm3           # C[k][jb..jb+1]
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm4, %xmm4
    lea     (%r15,%rcx,8), %r15
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lp2_k2
    vmovupd %xmm4, (%r12,%r10,8)
    add     $2, %r10
.Lp2_j2_done:

# ---- 1-wide remainder ----
    cmp     %rcx, %r10
    jge     .Lp2_j1_done
    vmovsd  (%r12,%r10,8), %xmm4
    vmulsd  %xmm4, %xmm1, %xmm4     # beta * D[i][jb]
    lea     (%r14,%r10,8), %r15
    xor     %eax, %eax
.Lp2_k1:
    vmovsd  (%r13,%rax,8), %xmm2    # tmp[i][k]
    vmulsd  (%r15), %xmm2, %xmm3    # * C[k][jb]
    vaddsd  %xmm3, %xmm4, %xmm4
    lea     (%r15,%rcx,8), %r15
    inc     %rax
    cmp     %rsi, %rax
    jl      .Lp2_k1
    vmovsd  %xmm4, (%r12,%r10,8)
.Lp2_j1_done:

    lea     (%r13,%rsi,8), %r13     # next tmp row (+8*nj)
    lea     (%r12,%rcx,8), %r12     # next D row   (+8*nl)
    inc     %rbx
    jmp     .Lp2_i
.Lp2_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
