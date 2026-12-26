# mm2 — GNU as, AT&T syntax, System V x86-64, AVX/FMA only (no AVX-512)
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
# beta exactly once per D element (at accumulator load), matching the
# specified floating point semantics.

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    # ---------- prologue ----------
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # stack args after 6 pushes: B=[rsp+56], C=[rsp+64], D=[rsp+72]

    movq  %rdi, %rbx            # rbx = ni
    movq  %rsi, %r12            # r12 = nj
    movq  %rdx, %r13            # r13 = nk
    movq  %rcx, %r14            # r14 = nl
    movq  %r12, %rbp
    shlq  $3, %rbp              # rbp = 8*nj (row stride of B and tmp)
    movq  56(%rsp), %rsi        # rsi = B base
    # r8 = tmp base, r9 = A base (already in place from the ABI)

    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha in all lanes (low half = alpha)
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta  in all lanes (low half = beta)

# =====================================================================
# PHASE 1: tmp = alpha * (A * B)
# =====================================================================
    xorl  %eax, %eax            # i = 0
.Li1:
    # r14 = A row base = A + i*8*nk
    movq  %rax, %r14
    imulq %r13, %r14
    shlq  $3, %r14
    addq  %r9, %r14
    # rcx = tmp store pointer = tmp row base (advanced +32 per chunk, +8 per tail col)
    movq  %rax, %rcx
    imulq %rbp, %rcx
    addq  %r8, %rcx
    # rdx = B chunk base pointer (advanced +32 per chunk)
    movq  %rsi, %rdx
    # r11 = number of 4-wide chunks = nj >> 2
    movq  %r12, %r11
    shrq  $2, %r11
    testq %r11, %r11
    jz    .Ltail1

.Lchunk1:                       # chunk c covers tmp columns 4c .. 4c+3
    movq  %r14, %rdi            # rdi walks A[i][k] (+8 per k)
    movq  %rdx, %r10            # r10 walks B[k][4c..] (+8*nj per k)
    movq  %r13, %r15            # r15 = k countdown (nk)
    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0
.Lk1:
    vbroadcastsd (%rdi), %ymm1
    vfmadd231pd (%r10), %ymm1, %ymm0   # acc += A[i][k] * B[k][j0..j0+3]
    addq  $8, %rdi
    addq  %rbp, %r10
    decq  %r15
    jnz   .Lk1
    vmulpd  %ymm14, %ymm0, %ymm0       # apply alpha exactly once
    vmovupd %ymm0, (%rcx)
    addq  $32, %rcx
    addq  $32, %rdx
    decq  %r11
    jnz   .Lchunk1

.Ltail1:                        # scalar tail: columns (nj & ~3) .. nj-1
    movq  %r12, %r11
    andq  $3, %r11
    testq %r11, %r11
    jz    .Lnexti1
    movq  %r12, %rdx
    andq  $-4, %rdx
    shlq  $3, %rdx
    addq  %rsi, %rdx            # rdx = B column base of first tail column
.Ltcol1:
    vxorpd %xmm5, %xmm5, %xmm5  # scalar accumulator = 0
    movq  %r14, %rdi            # A[i][k] walker
    movq  %rdx, %r10            # B[k][j] walker
    movq  %r13, %r15            # k countdown
.Ltk1:
    vmovsd (%rdi), %xmm4
    vmulsd (%r10), %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    addq  $8, %rdi
    addq  %rbp, %r10
    decq  %r15
    jnz   .Ltk1
    vmulsd %xmm14, %xmm5, %xmm5 # alpha exactly once (low lane of ymm14)
    vmovsd %xmm5, (%rcx)
    addq  $8, %rdx
    addq  $8, %rcx
    decq  %r11
    jnz   .Ltcol1

.Lnexti1:
    leaq  (%r14,%r13,8), %r14   # next A row
    incq  %rax
    cmpq  %rbx, %rax
    jb    .Li1

# =====================================================================
# PHASE 2: D = beta*D + tmp * C
# =====================================================================
    movq  %r14, %r15
    shlq  $3, %r15              # r15 = 8*nl (row stride of C and D)
    movq  64(%rsp), %r9         # r9 = C base
    movq  72(%rsp), %r13        # r13 = D base
    xorl  %eax, %eax            # i = 0

.Li2:
    # rdi = tmp row base = tmp + i*8*nj (persists across chunk loop,
    #      restored after every k loop by sub rbp)
    movq  %rax, %rdi
    imulq %rbp, %rdi
    addq  %r8, %rdi
    # rcx = D store pointer = D row base (advanced +32 per chunk, +8 per tail col)
    movq  %rax, %rcx
    imulq %r15, %rcx
    addq  %r13, %rcx
    # rdx = C chunk base pointer (advanced +32 per chunk)
    movq  %r9, %rdx
    # r11 = number of 4-wide chunks = nl >> 2
    movq  %r14, %r11
    shrq  $2, %r11
    testq %r11, %r11
    jz    .Ltail2

.Lchunk2:                       # chunk covers D columns 4c .. 4c+3
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0       # beta*D[i][j0..j0+3], applied once
    movq  %rdx, %r10            # r10 walks C[k][4c..] (+8*nl per k)
    movq  %r12, %rsi            # rsi = k countdown (nj)
.Lk2:
    vbroadcastsd (%rdi), %ymm1
    vfmadd231pd (%r10), %ymm1, %ymm0   # acc += tmp[i][k] * C[k][j0..j0+3]
    addq  $8, %rdi
    addq  %r15, %r10
    decq  %rsi
    jnz   .Lk2
    subq  %rbp, %rdi            # restore rdi = tmp row base for next chunk
    vmovupd %ymm0, (%rcx)
    addq  $32, %rcx
    addq  $32, %rdx
    decq  %r11
    jnz   .Lchunk2

.Ltail2:                        # scalar tail: columns (nl & ~3) .. nl-1
    movq  %r14, %r11
    andq  $3, %r11
    testq %r11, %r11
    jz    .Lnexti2
    movq  %r14, %rdx
    andq  $-4, %rdx
    shlq  $3, %rdx
    addq  %r9, %rdx             # rdx = C column base of first tail column
    # rdi = tmp row base (restored above, or i-loop computation if no chunks)
.Ltcol2:
    vmovsd (%rcx), %xmm5
    vmulsd %xmm15, %xmm5, %xmm5 # beta * D[i][j], applied once
    movq  %rdx, %r10            # C[k][j] walker
    movq  %r12, %rsi            # k countdown
.Ltk2:
    vmovsd (%rdi), %xmm4
    vmulsd (%r10), %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    addq  $8, %rdi
    addq  %r15, %r10
    decq  %rsi
    jnz   .Ltk2
    subq  %rbp, %rdi            # restore rdi = tmp row base for next column
    vmovsd %xmm5, (%rcx)
    addq  $8, %rdx
    addq  $8, %rcx
    decq  %r11
    jnz   .Ltcol2

.Lnexti2:
    incq  %rax
    cmpq  %rbx, %rax
    jb    .Li2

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
