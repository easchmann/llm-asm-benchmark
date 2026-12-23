# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V argument mapping:
#   ni=rdi  nj=rsi  nk=rdx  nl=rcx
#   alpha=xmm0  beta=xmm1
#   tmp=r8  A=r9   B/C/D on the stack
#
# Computes: D = alpha * A*B*C + beta * D   (tmp holds alpha*A*B)
# tmp is ni x nj, A is ni x nk, B is nk x nj, C is nj x nl, D is ni x nl,
# all row-major. Sizes are runtime values (>= 1).
#
# Fix vs. previous version: the packed vector loops must use vmulpd/vaddpd
# (double precision). vmulps/vaddps are single-precision packed ops and
# produce garbage on double data.

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15                      # 48 bytes pushed
    mov    56(%rsp), %r10            # B (base)
    mov    64(%rsp), %r11            # C (base)
    mov    72(%rsp), %r12            # D (base)

# ---------------------------------------------------------------------------
# Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
#
# Register roles:
#   rbx = i, rbp = k, rax = j
#   r13 = row i of tmp   (stride 8*nj)
#   r14 = row i of A     (stride 8*nk)
#   r15 = row k of B     (stride 8*nj, reset to B each i)
#   r9  = nj & -4 (vector loop bound); rsi = nj, rdx = nk, rdi = ni
#   ymm2 = broadcast s = alpha*A[i][k], ymm4/ymm5 = temporaries
# ---------------------------------------------------------------------------
    mov    %r9,  %r14                # r14 = A (row pointer)
    mov    %rsi, %r9
    and    $-4,  %r9                 # nj4 = nj & ~3
    mov    %r8,  %r13                # r13 = tmp (row pointer)
    xor    %ebx, %ebx                # i = 0
.Lp1_i:
    # --- set tmp row i to zero ---
    vxorpd %ymm5, %ymm5, %ymm5
    xor    %eax, %eax
.Lp1_zv:
    cmp    %r9,  %rax
    jae    .Lp1_zs
    vmovups %ymm5, (%r13,%rax,8)
    add    $4,   %rax
    jmp    .Lp1_zv
.Lp1_zs:
    vxorpd %xmm4, %xmm4, %xmm4
.Lp1_zl:
    cmp    %rsi, %rax
    jae    .Lp1_zd
    vmovsd %xmm4, (%r13,%rax,8)
    inc    %rax
    jmp    .Lp1_zl
.Lp1_zd:
    # --- accumulate alpha * A[i][k] * B[k][:] over k ---
    xor    %ebp, %ebp                # k = 0
    mov    %r10, %r15                # r15 = B (row k pointer)
.Lp1_k:
    vmulsd (%r14,%rbp,8), %xmm0, %xmm4    # s = alpha * A[i][k]
    vbroadcastsd %xmm4, %ymm2
    xor    %eax, %eax                # j = 0
.Lp1_jv:
    cmp    %r9,  %rax
    jae    .Lp1_js
    vmovups (%r13,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5   # s * B[k][j..j+3]
    vaddpd %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    add    $4,   %rax
    jmp    .Lp1_jv
.Lp1_js:
    cmp    %rsi, %rax
    jae    .Lp1_kd
    vmovsd (%r13,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5   # s * B[k][j]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    inc    %rax
    jmp    .Lp1_js
.Lp1_kd:
    lea    (%r15,%rsi,8), %r15       # next row of B
    inc    %rbp
    cmp    %rdx, %rbp
    jb     .Lp1_k
    lea    (%r13,%rsi,8), %r13       # next row of tmp
    lea    (%r14,%rdx,8), %r14       # next row of A
    inc    %rbx
    cmp    %rdi, %rbx
    jb     .Lp1_i

# ---------------------------------------------------------------------------
# Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
#
# Register roles:
#   rbx = i, rbp = j, rax = l
#   r13 = row i of tmp   (stride 8*nj)
#   r14 = row i of D     (stride 8*nl)
#   r15 = row j of C     (stride 8*nl, reset to C each i)
#   r9  = nl & -4; rcx = nl, rsi = nj, rdi = ni
#   ymm3 = broadcast beta, ymm2 = broadcast tmp[i][j], ymm4/ymm5 temps
# ---------------------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm3
    mov    %rcx, %r9
    and    $-4,  %r9                 # nl4 = nl & ~3
    mov    %r8,  %r13                # r13 = tmp (row pointer)
    mov    %r12, %r14                # r14 = D (row pointer)
    xor    %ebx, %ebx                # i = 0
.Lp2_i:
    # --- scale D row i by beta ---
    xor    %eax, %eax
.Lp2_sv:
    cmp    %r9,  %rax
    jae    .Lp2_ss
    vmovups (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    add    $4,   %rax
    jmp    .Lp2_sv
.Lp2_ss:
    cmp    %rcx, %rax
    jae    .Lp2_sd
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    inc    %rax
    jmp    .Lp2_ss
.Lp2_sd:
    # --- accumulate tmp[i][j] * C[j][:] over j ---
    xor    %ebp, %ebp                # j = 0
    mov    %r11, %r15                # r15 = C (row j pointer)
.Lp2_j:
    vbroadcastsd (%r13,%rbp,8), %ymm2    # s = tmp[i][j]
    xor    %eax, %eax                # l = 0
.Lp2_lv:
    cmp    %r9,  %rax
    jae    .Lp2_ls
    vmovups (%r14,%rax,8), %ymm4
    vmulpd (%r15,%rax,8), %ymm2, %ymm5   # s * C[j][l..l+3]
    vaddpd %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    add    $4,   %rax
    jmp    .Lp2_lv
.Lp2_ls:
    cmp    %rcx, %rax
    jae    .Lp2_ld
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd (%r15,%rax,8), %xmm2, %xmm5   # s * C[j][l]
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    inc    %rax
    jmp    .Lp2_ls
.Lp2_ld:
    lea    (%r15,%rcx,8), %r15       # next row of C
    inc    %rbp
    cmp    %rsi, %rbp
    jb     .Lp2_j
    lea    (%r13,%rsi,8), %r13       # next row of tmp
    lea    (%r14,%rcx,8), %r14       # next row of D
    inc    %rbx
    cmp    %rdi, %rbx
    jb     .Lp2_i

# ---------------------------------------------------------------------------
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    vzeroupper
    ret
    .size mm2, .-mm2
