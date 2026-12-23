# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes (in two phases):
#   phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
#   phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
#
# Register usage (System V ABI):
#   ni: rdi, nj: rsi, nk: rdx, nl: rcx, tmp: r8, A: r9,
#   alpha: xmm0, beta: xmm1, B: stack 56(%rsp), C: 64(%rsp), D: 72(%rsp)
#
# Phase 1 (tmp = alpha * A * B):
#   rbx = i, r13 = &tmp[i][0] (step 8*nj), r14 = &A[i][0] (step 8*nk),
#   rbp = k, r15 = &B[k][0] (step 8*nj), rax = j, r9 = nj & -4,
#   r10 = B base, xmm2 = broadcast alpha*A[i][k]
# Phase 2 (D = beta*D + tmp*C):
#   rbx = i, r13 = &tmp[i][0] (step 8*nj), r14 = &D[i][0] (step 8*nl),
#   rbp = j, r15 = &C[j][0] (step 8*nl), rax = l, r9 = nl & -4,
#   r11 = C base, r12 = D base, ymm2 = broadcast tmp[i][j], ymm3 = beta
# xmm4/xmm5 are vector/scalar temporaries.

    .text
    .globl  mm2
    .p2align 4
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # now: 0(%rsp)=saved r15, ..., 48(%rsp)=return address,
    #      56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D
    mov     56(%rsp), %r10          # r10 = B
    mov     64(%rsp), %r11          # r11 = C
    mov     72(%rsp), %r12          # r12 = D

    mov     %r9,  %r14              # r14 = &A[0][0]
    mov     %r8,  %r13              # r13 = &tmp[0][0]
    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta (broadcast, for phase 2)
    mov     %rsi, %r9
    and     $-4,  %r9               # r9 = nj & -4
    xor     %ebx, %ebx              # i = 0

# ---------------- Phase 1: tmp = alpha * A * B ----------------
.Lp1_row:
    # set row i of tmp to zero
    vxorpd  %ymm4, %ymm4, %ymm4
    xor     %eax, %eax              # j = 0
.Lz_vec:
    cmp     %r9,  %rax              # j < nj & -4 ?
    jge     .Lz_tail
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4,   %rax
    jmp     .Lz_vec
.Lz_tail:
    cmp     %rsi, %rax              # j < nj ?
    jge     .Lz_done
    movq    $0,   (%r13,%rax,8)
    inc     %rax
    jmp     .Lz_tail
.Lz_done:

    # for k = 0 .. nk-1:  tmp[i][j] += alpha*A[i][k] * B[k][j]
    xor     %ebp, %ebp              # k = 0
    mov     %r10, %r15              # r15 = &B[0][0]
.Lp1_k:
    cmp     %rdx, %rbp              # k < nk ?
    jge     .Lp1_kend
    vmulsd  (%r14,%rbp,8), %xmm0, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xor     %eax, %eax              # j = 0
.Lp1_j:
    cmp     %r9,  %rax              # j < nj & -4 ?
    jge     .Lp1_jt
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    add     $4,   %rax
    jmp     .Lp1_j
.Lp1_jt:
    cmp     %rsi, %rax              # j < nj ?
    jge     .Lp1_je
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    inc     %rax
    jmp     .Lp1_jt
.Lp1_je:
    lea     (%r15,%rsi,8), %r15     # next row of B
    inc     %rbp
    jmp     .Lp1_k
.Lp1_kend:
    lea     (%r13,%rsi,8), %r13     # next row of tmp
    lea     (%r14,%rdx,8), %r14     # next row of A
    inc     %rbx
    cmp     %rdi, %rbx              # i < ni ?
    jl      .Lp1_row

# ---------------- Phase 2: D = beta*D + tmp*C ----------------
    mov     %r8,  %r13              # r13 = &tmp[0][0]
    mov     %r12, %r14              # r14 = &D[0][0]
    mov     %rcx, %r9
    and     $-4,  %r9               # r9 = nl & -4
    xor     %ebx, %ebx              # i = 0

.Lp2_row:
    # D row i *= beta
    xor     %eax, %eax              # l = 0
.Lp2_sc:
    cmp     %r9,  %rax              # l < nl & -4 ?
    jge     .Lp2_sct
    vmulpd  (%r14,%rax,8), %ymm3, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4,   %rax
    jmp     .Lp2_sc
.Lp2_sct:
    cmp     %rcx, %rax              # l < nl ?
    jge     .Lp2_scd
    vmulsd  (%r14,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    jmp     .Lp2_sct
.Lp2_scd:

    # for j = 0 .. nj-1:  D[i][l] += tmp[i][j] * C[j][l]
    xor     %ebp, %ebp              # j = 0
    mov     %r11, %r15              # r15 = &C[0][0]
.Lp2_j:
    cmp     %rsi, %rbp              # j < nj ?
    jge     .Lp2_je
    vbroadcastsd (%r13,%rbp,8), %ymm2     # ymm2 = tmp[i][j]
    xor     %eax, %eax              # l = 0
.Lp2_l:
    cmp     %r9,  %rax              # l < nl & -4 ?
    jge     .Lp2_lt
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8), %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4,   %rax
    jmp     .Lp2_l
.Lp2_lt:
    cmp     %rcx, %rax              # l < nl ?
    jge     .Lp2_le
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  (%r15,%rax,8), %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    jmp     .Lp2_lt
.Lp2_le:
    lea     (%r15,%rcx,8), %r15     # next row of C
    inc     %rbp
    jmp     .Lp2_j
.Lp2_je:
    lea     (%r13,%rsi,8), %r13     # next row of tmp
    lea     (%r14,%rcx,8), %r14     # next row of D
    inc     %rbx
    cmp     %rdi, %rbx              # i < ni ?
    jl      .Lp2_row

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
