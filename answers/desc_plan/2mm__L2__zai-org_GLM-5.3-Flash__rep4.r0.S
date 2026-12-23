# ---------------------------------------------------------------------------
# mm2 -- x86-64 GNU assembler (AT&T), System V AMD64, leaf routine.
#
#   void mm2(long ni, long nj, long nk, long nl,
#            double alpha, double beta,
#            double *tmp, const double *A, const double *B,
#            const double *C, double *D)
#
# Computes:  tmp = alpha*A*B   (ni x nk) * (nk x nj) -> (ni x nj)
#            D   = beta*D + tmp*C   (ni x nj) * (nj x nl) -> (ni x nl)
#
# Fix vs. plan: the plan used FMA3 (vfmadd*) which is outside the allowed
# ISA list (SSE2/AVX/AVX2), so all FMAs were replaced with explicit
# vmulpd/vaddpd pairs; AVX2 register-form vbroadcastsd was replaced with
# the AVX1 memory form.  Phase 2 vectorizes over the D/C column index j
# (a C row (p, j..j+3) is contiguous, so a plain ymm load feeds the FMA-less
# mul/add) instead of the complicated in-register roll-in/rotate scheme.
# The math is unchanged and matches the plan:
#   Phase 1: tmp(i,j) = sum_k alpha*A(i,k)*B(k,j)
#   Phase 2: D(i,j)   = beta*D(i,j) + sum_p tmp(i,p)*C(p,j)
#
# Only 256-bit AVX instructions are used (no AVX-512, no SSE/legacy mixing).
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl mm2
    .type  mm2, @function
mm2:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp                  # 6 pushes + 8 -> rsp 16-byte aligned

    # Stack args after the adjustments above:
    #   entry: B at rsp0+8, C at rsp0+16, D at rsp0+24; rsp now = rsp0-56
    mov    64(%rsp), %r10            # r10 = B
    mov    72(%rsp), %r11            # r11 = C
    mov    80(%rsp), %r14            # r14 = D

    mov    %rdi, %r15                # r15 = ni   (persists for both phases)
    mov    %rsi, %rbp                # rbp = nj
    mov    %rdx, %r12                # r12 = nk
    mov    %rcx, %r13                # r13 = nl

    # ymm15 = broadcast(alpha), ymm14 = broadcast(beta) via reserved slot
    vmovsd %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm15      # alpha broadcast
    vmovsd %xmm1, (%rsp)
    vbroadcastsd (%rsp), %ymm14      # beta broadcast
    vxorpd %xmm4, %xmm4, %xmm4       # ymm4 = all zeros (for clearing tmp)

# ===================== Phase 1: tmp = alpha * A * B =========================
# rdi = current tmp row, rsi = current A row (advanced by row stride per i)
# rax = current B row, rdx = k index, rcx = j index, r9 = scratch
    mov    %r8,  %rdi                # tmp row base
    mov    %r9,  %rsi                # A   row base
    mov    %r15, %rbx                # row countdown = ni
.Lrow1:
    # ---- zero the nj doubles of this tmp row ----
    xor    %ecx, %ecx                # j = 0
.Lzvec:
    lea    4(%rcx), %r9
    cmp    %rbp, %r9                 # j+4 <= nj ?
    ja     .Lztail
    vmovupd %ymm4, (%rdi,%rcx,8)
    add    $4, %rcx
    jmp    .Lzvec
.Lztail:
    cmp    %rbp, %rcx
    jae    .Lkinit
    vmovsd %xmm4, (%rdi,%rcx,8)
    inc    %rcx
    jmp    .Lztail

.Lkinit:
    mov    %r10, %rax                # rax = B row (k = 0)
    xor    %edx, %edx                # k = 0
.Lk:
    cmp    %r12, %rdx                # k == nk ?
    jae    .Lkdone
    vbroadcastsd (%rsi,%rdx,8), %ymm2   # all lanes = A(i,k)
    vmulpd  %ymm15, %ymm2, %ymm2        # *= alpha  -> lanes = alpha*A(i,k)
    xor    %ecx, %ecx                   # j = 0
.Ljvec:
    lea    4(%rcx), %r9
    cmp    %rbp, %r9                 # j+4 <= nj ?
    ja     .Ljtail
    vmovupd (%rax,%rcx,8), %ymm1        # B(k, j..j+3)
    vmulpd  %ymm2, %ymm1, %ymm1         # alpha*A(i,k)*B
    vmovupd (%rdi,%rcx,8), %ymm3        # tmp(j..j+3)
    vaddpd  %ymm1, %ymm3, %ymm3         # accumulate
    vmovupd %ymm3, (%rdi,%rcx,8)
    add    $4, %rcx
    jmp    .Ljvec
.Ljtail:                             # last (nj & 3) columns, scalar
    cmp    %rbp, %rcx
    jae    .Ljdone
    vmovsd (%rax,%rcx,8), %xmm5         # B(k,j)
    vmulsd %xmm2, %xmm5, %xmm5          # alpha*A(i,k)*B(k,j)
    vmovsd (%rdi,%rcx,8), %xmm6         # tmp(i,j)
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rdi,%rcx,8)
    inc    %rcx
    jmp    .Ljtail
.Ljdone:
    inc    %rdx                        # k++
    lea    (%rax,%rbp,8), %rax         # B row += nj*8 bytes
    jmp    .Lk
.Lkdone:
    lea    (%rsi,%r12,8), %rsi         # A row   += nk*8 bytes
    lea    (%rdi,%rbp,8), %rdi         # tmp row += nj*8 bytes
    dec    %rbx
    jnz    .Lrow1

# ===================== Phase 2: D = beta*D + tmp*C ==========================
# rsi = current tmp row, rdi = current D row, rdx = current C row,
# rcx = p index, rax = j index, r9 = scratch
    mov    %r8,  %rsi                # tmp row base
    mov    %r14, %rdi                # D   row base
    mov    %r15, %rbx                # row countdown = ni
.Lrow2:
    # ---- D(i, :) *= beta ----
    xor    %eax, %eax                # j = 0
.Lbsvec:
    lea    4(%rax), %r9
    cmp    %r13, %r9                 # j+4 <= nl ?
    ja     .Lbstail
    vmovupd (%rdi,%rax,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1        # beta * D
    vmovupd %ymm1, (%rdi,%rax,8)
    add    $4, %rax
    jmp    .Lbsvec
.Lbstail:
    cmp    %r13, %rax
    jae    .Lpinit
    vmovsd (%rdi,%rax,8), %xmm3
    vmulsd %xmm14, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi,%rax,8)
    inc    %rax
    jmp    .Lbstail

.Lpinit:
    mov    %r11, %rdx                # rdx = C row for p = 0
    xor    %ecx, %ecx                # p = 0
.Lp:
    cmp    %rbp, %rcx                # p == nj ?
    jae    .Lpdone
    vbroadcastsd (%rsi,%rcx,8), %ymm0   # all lanes = tmp(i,p)
    xor    %eax, %eax                   # j = 0
.Lj2vec:
    lea    4(%rax), %r9
    cmp    %r13, %r9                 # j+4 <= nl ?
    ja     .Lj2tail
    vmovupd (%rdx,%rax,8), %ymm2        # C(p, j..j+3)   (contiguous in C)
    vmulpd  %ymm0, %ymm2, %ymm2         # tmp(i,p)*C
    vmovupd (%rdi,%rax,8), %ymm1        # D(i, j..j+3)
    vaddpd  %ymm2, %ymm1, %ymm1         # accumulate rank-1 update
    vmovupd %ymm1, (%rdi,%rax,8)
    add    $4, %rax
    jmp    .Lj2vec
.Lj2tail:
    cmp    %r13, %rax
    jae    .Lj2done
    vmovsd (%rdx,%rax,8), %xmm2         # C(p,j)
    vmulsd %xmm0, %xmm2, %xmm2          # tmp(i,p)*C(p,j)
    vmovsd (%rdi,%rax,8), %xmm3         # D(i,j)
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi,%rax,8)
    inc    %rax
    jmp    .Lj2tail
.Lj2done:
    lea    (%rdx,%r13,8), %rdx         # C row += nl*8 bytes
    inc    %rcx                        # p++
    jmp    .Lp
.Lpdone:
    lea    (%rsi,%rbp,8), %rsi         # tmp row += nj*8 bytes
    lea    (%rdi,%r13,8), %rdi         # D   row += nl*8 bytes
    dec    %rbx
    jnz    .Lrow2

    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm2, .-mm2
