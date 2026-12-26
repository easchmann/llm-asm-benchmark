# mm2 — GNU as, AT&T syntax, System V x86-64, AVX/AVX2/FMA (no AVX-512)
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Phase 1: tmp[i][j] = alpha * ( sum_k A[i][k]*B[k][j] )
# Phase 2: D[i][j]   = beta*D[i][j] + ( sum_k tmp[i][k]*C[k][j] )
#
# alpha is applied exactly once per tmp element (after the full k-sum),
# beta exactly once per D element (applied to the loaded D chunk before
# the k-sum), matching the specified floating point semantics.

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    # ---------- prologue ----------
    # entry stack: [rsp]=ret, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # after 6 pushes: [rsp+56]=B, [rsp+64]=C, [rsp+72]=D

    movq  %rdi, %rbx            # rbx = ni (kept as a value, not a countdown)
    movq  %rsi, %r12            # r12 = nj
    movq  %rdx, %r13            # r13 = nk
    movq  %rcx, %r14            # r14 = nl
    movq  %r12, %rbp
    shlq  $3, %rbp              # rbp = 8*nj (row stride of B and tmp)
    movq  %r14, %r15
    shlq  $3, %r15              # r15 = 8*nl (row stride of C and D)

    movq  %r8, %r11             # r11 = tmp base (temporary)
    movq  %r9, %r8              # r8  = A base (fixed for phase 1)
    movq  %r11, %r9             # r9  = tmp row base (walks +8*nj per row)
    movq  56(%rsp), %rdx        # rdx = B base (fixed for phase 1)

    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha in all lanes (low half = alpha)
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta  in all lanes (low half = beta)

# =====================================================================
# PHASE 1: tmp = alpha * (A * B)
# =====================================================================
# Register roles (phase 1):
#   rbx = ni, r12 = nj, r13 = nk, r14 = nl, rbp = 8*nj, r15 = 8*nl
#   r8  = A row base        (advances +8*nk per row)
#   r9  = tmp row base      (advances +8*nj per row, continuous)
#   rdx = B base            (fixed)
#   rcx = B chunk pointer   (reset per row from rdx, +32 per chunk,
#                            +8 per tail column)
#   rax = i countdown, rsi = A element walker, r10 = B row walker,
#   r11 = chunk countdown / tail count, rdi = k countdown
    movq  %rbx, %rax            # i countdown = ni
.Lp1i:
    movq  %rdx, %rcx            # B chunk pointer = B + 8*j0
    movq  %r12, %r11
    shrq  $2, %r11              # chunk count = nj >> 2
    testq %r11, %r11
    jz    .Lp1tail

.Lp1chunk:                      # chunk covers columns 4c .. 4c+3
    movq  %r8,  %rsi            # A walker = A row base
    movq  %rcx, %r10            # B row walker = chunk pointer
    movq  %r13, %rdi            # k countdown = nk
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0
.Lp1k:
    vbroadcastsd (%rsi), %ymm1          # A[i][k] in all lanes
    vfmadd231pd (%r10), %ymm1, %ymm0    # acc += A[i][k] * B[k][j0..j0+3]
    addq  $8, %rsi
    addq  %rbp, %r10
    decq  %rdi
    jnz   .Lp1k
    vmulpd  %ymm14, %ymm0, %ymm0        # alpha, applied exactly once
    vmovupd %ymm0, (%r9)
    addq  $32, %r9              # next tmp chunk
    addq  $32, %rcx             # next B chunk
    decq  %r11
    jnz   .Lp1chunk

.Lp1tail:                       # scalar tail: columns (nj & ~3) .. nj-1
    movq  %r12, %r11
    andq  $3, %r11
    testq %r11, %r11
    jz    .Lp1next
.Lp1tcol:
    vxorpd %xmm5, %xmm5, %xmm5  # scalar accumulator = 0
    movq  %r8,  %rsi            # A walker = row base
    movq  %rcx, %r10            # B[k][j] walker (rcx = B + 8*j)
    movq  %r13, %rdi            # k countdown
.Lp1tk:
    vmovsd (%rsi), %xmm4
    vmulsd (%r10), %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    addq  $8, %rsi
    addq  %rbp, %r10
    decq  %rdi
    jnz   .Lp1tk
    vmulsd %xmm14, %xmm5, %xmm5         # alpha, applied exactly once
    vmovsd %xmm5, (%r9)
    addq  $8, %r9
    addq  $8, %rcx
    decq  %r11
    jnz   .Lp1tcol

.Lp1next:
    leaq  (%r8,%r13,8), %r8     # next A row (advance 8*nk bytes)
    decq  %rax
    jnz   .Lp1i

# =====================================================================
# PHASE 2: D = beta*D + tmp * C
# =====================================================================
# At this point r9 = tmp base + ni*8*nj, rbx = ni, rbp = 8*nj.
# Recover tmp base, then switch register roles:
#   r8  = tmp row base      (advances +8*nj per row)
#   r9  = tmp element walker (reset per chunk from r8, +8 per k)
#   rdx = C base            (fixed)
#   rcx = D row/chunk pointer (reset per row from stack, +32 per chunk,
#                             +8 per tail column)
#   rsi = C chunk pointer   (reset per row from rdx, +32 per chunk,
#                            +8 per tail column)
#   rax = i countdown, r10 = C row walker,
#   r11 = chunk countdown / tail count, rdi = k countdown (nj)
    movq  %rbx, %rax
    imulq %rbp, %rax            # ni * 8*nj
    subq  %rax, %r9             # r9 = tmp base
    movq  %r9, %r8              # r8 = tmp row base
    movq  64(%rsp), %rdx        # rdx = C base
    movq  72(%rsp), %rcx        # rcx = D base (walks through D)
    movq  %rbx, %rax            # i countdown = ni

.Lp2i:
    movq  %rdx, %rsi            # C chunk pointer = C + 8*j0
    movq  %r14, %r11
    shrq  $2, %r11              # chunk count = nl >> 2
    testq %r11, %r11
    jz    .Lp2tail

.Lp2chunk:                      # chunk covers D columns 4c .. 4c+3
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0        # beta*D[i][j0..j0+3], applied once
    movq  %r8,  %r9             # tmp walker = tmp row base
    movq  %rsi, %r10            # C row walker = chunk pointer
    movq  %r12, %rdi            # k countdown = nj
.Lp2k:
    vbroadcastsd (%r9), %ymm1           # tmp[i][k] in all lanes
    vfmadd231pd (%r10), %ymm1, %ymm0    # acc += tmp[i][k] * C[k][j0..j0+3]
    addq  $8, %r9
    addq  %r15, %r10
    decq  %rdi
    jnz   .Lp2k
    vmovupd %ymm0, (%rcx)
    addq  $32, %rcx             # next D chunk
    addq  $32, %rsi             # next C chunk
    decq  %r11
    jnz   .Lp2chunk

.Lp2tail:                       # scalar tail: columns (nl & ~3) .. nl-1
    movq  %r14, %r11
    andq  $3, %r11
    testq %r11, %r11
    jz    .Lp2next
.Lp2tcol:
    vmovsd (%rcx), %xmm5
    vmulsd %xmm15, %xmm5, %xmm5         # beta*D[i][j], applied once
    movq  %r8,  %r9             # tmp walker = row base
    movq  %rsi, %r10            # C[k][j] walker (rsi = C + 8*j)
    movq  %r12, %rdi            # k countdown
.Lp2tk:
    vmovsd (%r9), %xmm4
    vmulsd (%r10), %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    addq  $8, %r9
    addq  %r15, %r10
    decq  %rdi
    jnz   .Lp2tk
    vmovsd %xmm5, (%rcx)
    addq  $8, %r9               # reset tmp walker for next column
    addq  $8, %rcx
    addq  $8, %rsi
    decq  %r11
    jnz   .Lp2tcol

.Lp2next:
    addq  %rbp, %r8             # next tmp row (advance 8*nj bytes)
    decq  %rax
    jnz   .Lp2i

    # ---------- epilogue ----------
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size   mm2, .-mm2
