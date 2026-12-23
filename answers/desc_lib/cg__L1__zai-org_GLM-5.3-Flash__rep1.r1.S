# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Conjugate gradient on an nx x ny x nz grid with the 7-point
# (6-neighbour) Laplacian stencil.  work holds 3*n doubles, used as:
#   work[0..n)   : r
#   work[n..2n)  : p
#   work[2n..3n) : q (also used as scratch for A(x) in the setup)
# where n = nx*ny*nz.

    .text
    .globl  cg
    .type   cg, @function

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    # Stack frame relative to %rsp:
    #   0: nx    8: ny   16: nz   24: ist (=ny*nz)   32: n (=nx*ny*nz)
    #  40: iters 48: b    56: x    64: work
    #  72: rr    80: alpha / beta
    movq    %rdi, (%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rsi, %r11
    imulq   %rdx, %r11                  # ist = ny*nz
    movq    %r11, 24(%rsp)
    movq    %rdi, %r10
    imulq   %rsi, %r10
    imulq   %rdx, %r10                  # n = nx*ny*nz
    movq    %r10, 32(%rsp)
    movq    %rcx, 40(%rsp)              # iters
    movq    %r8, 48(%rsp)               # b
    movq    %r9, 56(%rsp)               # x
    movq    160(%rsp), %r10             # work (7th arg: entry rsp+8, +48 pushed, +104 subbed)
    movq    %r10, 64(%rsp)

    movq    64(%rsp), %r13              # r13 = work base = r slot
    movq    32(%rsp), %r14              # r14 = n
    leaq    (%r13,%r14,8), %r15         # r15 = p slot = work + 8n
    movq    56(%rsp), %rbp              # rbp = x
    movq    48(%rsp), %r12              # r12 = b

    # ---------------- r = b - A(x);  rr = r.r ----------------
    movq    %rbp, %rdi                  # u = x
    leaq    (%r15,%r14,8), %rsi         # y = q slot (scratch)
    movq    %rsp, %rdx                  # meta
    call    .Lmatvec

    leaq    (%r15,%r14,8), %r8          # q walk
    movq    %r13, %r9                   # r walk
    movq    %r12, %r10                  # b walk
    movq    %r14, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator
.Lst1v:
    cmpq    $4, %rcx
    jb      .Lst1t
    vmovupd (%r10), %ymm1
    vmovupd (%r8), %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1         # b - q
    vmovupd %ymm1, (%r9)                # r[i] = b[i] - A(x)[i]
    vmulpd  %ymm1, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r10
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .Lst1v
.Lst1t:
    vxorpd  %xmm5, %xmm5, %xmm5         # scalar accumulator
.Lst1t2:
    testq   %rcx, %rcx
    je      .Lst1h
    movsd   (%r10), %xmm1
    movsd   (%r8), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r9)
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm5
    addq    $8, %r10
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jmp     .Lst1t2
.Lst1h:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm5, %xmm0
    movsd   %xmm0, 72(%rsp)             # rr = r.r

    # ---------------- p = r ----------------
    movq    %r13, %rdi
    movq    %r15, %rsi
    movq    %r14, %rcx
.Lpcv:
    cmpq    $4, %rcx
    jb      .Lpct
    vmovupd (%rdi), %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lpcv
.Lpct:
    testq   %rcx, %rcx
    je      .Lpce
    movsd   (%rdi), %xmm1
    movsd   %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lpct
.Lpce:

    movq    40(%rsp), %rbx              # iteration counter
.Liter:
    testq   %rbx, %rbx
    je      .Ldone

    # ---------------- q = A(p) ----------------
    movq    %r15, %rdi                  # u = p
    leaq    (%r15,%r14,8), %rsi         # y = q slot
    movq    %rsp, %rdx                  # meta
    call    .Lmatvec

    # ---------------- pq = p.q ;  alpha = rr / pq ----------------
    movq    %r15, %rdi
    leaq    (%r15,%r14,8), %rsi
    movq    %r14, %rdx
    call    .Ldot
    movsd   72(%rsp), %xmm1             # rr (old)
    divsd   %xmm0, %xmm1                # alpha = rr / pq
    movsd   %xmm1, 80(%rsp)
    vbroadcastsd 80(%rsp), %ymm3

    # ---------------- x += alpha * p ----------------
    movq    %rbp, %rdi                  # x walk
    movq    %r15, %rsi                  # p walk
    movq    %r14, %rcx
.Lxuv:
    cmpq    $4, %rcx
    jb      .Lxut
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2         # alpha * p
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lxuv
.Lxut:
    testq   %rcx, %rcx
    je      .Lxue
    movsd   (%rdi), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lxut
.Lxue:

    # ---------------- r -= alpha * q ----------------
    leaq    (%r15,%r14,8), %rsi         # q walk
    movq    %r13, %rdi                  # r walk
    movq    %r14, %rcx
.Lruv:
    cmpq    $4, %rcx
    jb      .Lrut
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2         # alpha * q
    vsubpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lruv
.Lrut:
    testq   %rcx, %rcx
    je      .Lrue
    movsd   (%rdi), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm3, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lrut
.Lrue:

    # ---------------- rr_new = r.r ;  beta = rr_new / rr ----------------
    movq    %r13, %rdi
    movq    %r13, %rsi
    movq    %r14, %rdx
    call    .Ldot
    movsd   72(%rsp), %xmm1             # rr (old)
    movsd   %xmm0, 72(%rsp)             # rr = rr_new
    divsd   %xmm1, %xmm0                # beta = rr_new / rr
    movsd   %xmm0, 80(%rsp)
    vbroadcastsd 80(%rsp), %ymm3

    # ---------------- p = r + beta * p ----------------
    movq    %r15, %rdi                  # p walk
    movq    %r13, %rsi                  # r walk
    movq    %r14, %rcx
.Lpuv:
    cmpq    $4, %rcx
    jb      .Lput
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1         # beta * p
    vmovupd (%rsi), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lpuv
.Lput:
    testq   %rcx, %rcx
    je      .Lpue
    movsd   (%rdi), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%rsi), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lput
.Lpue:

    decq    %rbx
    jmp     .Liter

.Ldone:
    vzeroupper
    movsd   72(%rsp), %xmm0             # return rr
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   cg, .-cg

# ---------------------------------------------------------------------------
# .Ldot(double *a = %rdi, double *b = %rsi, long n = %rdx) -> xmm0 = sum a[i]*b[i]
# Clobbers: rcx, rdi, rsi, xmm0-3, ymm0-2.  Preserves rbx/rbp/r12-15.
# ---------------------------------------------------------------------------
.Ldot:
    movq    %rdx, %rcx
    vxorpd  %ymm2, %ymm2, %ymm2         # vector accumulator
.Ldotv:
    cmpq    $4, %rcx
    jb      .Ldott
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Ldotv
.Ldott:
    vxorpd  %xmm3, %xmm3, %xmm3         # scalar accumulator
.Ldott2:
    testq   %rcx, %rcx
    je      .Ldoth
    movsd   (%rdi), %xmm0
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Ldott2
.Ldoth:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2         # xmm2 = [d0+d2, d1+d3]
    movhlps %xmm2, %xmm0                # xmm0[63:0] = d1+d3
    addsd   %xmm0, %xmm2
    movsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0                # add scalar tail
    ret

# ---------------------------------------------------------------------------
# .Lmatvec(double *u = %rdi, double *y = %rsi, meta = %rdx)
#   y[i,j,k] = 6*u[i,j,k] - u[i-1,j,k] - u[i+1,j,k]
#              - u[i,j-1,k] - u[i,j+1,k] - u[i,j,k-1] - u[i,j,k+1]
#   (out-of-grid neighbours are simply dropped)
# meta layout: 0:nx  8:ny  16:nz  24:ist(=ny*nz)
# Preserves rbx/rbp/r12-r15.  Clobbers other gp regs and xmm/ymm.
# Row processing:
#   1) y_row = 6*u_row
#   2) y_row -= u_row - ist     if i > 0
#   3) y_row -= u_row + ist     if i < nx-1
#   4) y_row -= u_row - nz      if j > 0
#   5) y_row -= u_row + nz      if j < ny-1
#   6) k-direction corrections (neighbours only exist inside 0..nz-1)
# ---------------------------------------------------------------------------
.Lmatvec:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdx, %rbx                  # meta base
    movq    (%rbx), %r9                 # nx
    movq    8(%rbx), %r11               # ny
    movq    16(%rbx), %r12              # nz (j stride)
    movq    24(%rbx), %r13              # ist (i stride)
    movq    %rdi, %r14                  # u base
    movq    %rsi, %r15                  # y base

    xorl    %r8d, %r8d                  # i = 0
.Lmv1:
    cmpq    %r9, %r8
    jae     .Lmv9
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r14, %rax                  # rax = u row (i,0,0)
    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r15, %rdx                  # rdx = y row (i,0,0)
    xorl    %r10d, %r10d                # j = 0
.Lmv2:
    cmpq    %r11, %r10
    jae     .Lmv8

    # (1) y_row = 6 * u_row
    movq    %rax, %rdi
    movq    %rdx, %rsi
    call    .Lm6

    # (2) i-1 neighbour (subtracted)
    testq   %r8, %r8
    jz      .Lmv3
    movq    %rax, %rdi
    subq    %r13, %rdi
    movq    %rdx, %rsi
    call    .Lms
.Lmv3:
    # (3) i+1 neighbour (subtracted)
    leaq    1(%r8), %rcx
    cmpq    %r9, %rcx
    jae     .Lmv4
    movq    %rax, %rdi
    addq    %r13, %rdi
    movq    %rdx, %rsi
    call    .Lms
.Lmv4:
    # (4) j-1 neighbour (subtracted)
    testq   %r10, %r10
    jz      .Lmv5
    movq    %rax, %rdi
    subq    %r12, %rdi
    movq    %rdx, %rsi
    call    .Lms
.Lmv5:
    # (5) j+1 neighbour (subtracted)
    leaq    1(%r10), %rcx
    cmpq    %r11, %rcx
    jae     .Lmv6
    movq    %rax, %rdi
    addq    %r12, %rdi
    movq    %rdx, %rsi
    call    .Lms
.Lmv6:
    # (6) k-direction: only if nz > 1
    cmpq    $1, %r12
    je      .Lmv7
    # k=0: y[0] -= u[1]
    movsd   8(%rax), %xmm1
    movsd   (%rdx), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx)
    # k = 1 .. nz-2 : y[k] -= u[k-1] + u[k+1]
    movq    %r12, %rcx
    subq    $2, %rcx
    jle     .LmvF3
    leaq    8(%rax), %rdi               # -> u[k], k=1
    leaq    8(%rdx), %rsi               # -> y[k], k=1
.LmvF2:
    movsd   -8(%rdi), %xmm1
    movsd   8(%rdi), %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%rsi), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jne     .LmvF2
.LmvF3:
    # k = nz-1 : y[nz-1] -= u[nz-2]
    movq    %r12, %rcx
    shlq    $3, %rcx
    subq    $8, %rcx                    # offset of last element
    movsd   (%rdx,%rcx), %xmm2          # y[nz-1]
    movsd   -8(%rax,%rcx), %xmm1        # u[nz-2]
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%rcx)
.Lmv7:
    incq    %r10
    addq    %r12, %rax                  # next j row (u)
    addq    %r12, %rdx                  # next j row (y)
    jmp     .Lmv2
.Lmv8:
    incq    %r8
    jmp     .Lmv1
.Lmv9:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# ---------------------------------------------------------------------------
# .Lm6(dst row = %rsi) : dst[k] = 6 * src[k];  src = %rdi
# Length = nz, read from meta via %rbx.  Clobbers rcx, rdi, rsi, xmm0/1, ymm0/1.
# ---------------------------------------------------------------------------
.Lm6:
    movq    16(%rbx), %rcx              # nz
    vbroadcastsd .Lc6(%rip), %ymm0     # 6.0 in all lanes
.Lm6v:
    cmpq    $4, %rcx
    jb      .Lm6t
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lm6v
.Lm6t:
    testq   %rcx, %rcx
    je      .Lm6e
    movsd   (%rdi), %xmm1
    mulsd   %xmm0, %xmm1                # low lane of ymm0 = 6.0
    movsd   %xmm1, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lm6t
.Lm6e:
    ret

# ---------------------------------------------------------------------------
# .Lms(dst row = %rsi) : dst[k] -= src[k];  src = %rdi
# Length = nz, read from meta via %rbx.  Clobbers rcx, rdi, rsi, xmm0/1, ymm0-2.
# ---------------------------------------------------------------------------
.Lms:
    movq    16(%rbx), %rcx              # nz
.Lmsv:
    cmpq    $4, %rcx
    jb      .Lmst
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lmsv
.Lmst:
    testq   %rcx, %rcx
    je      .Lmse
    movsd   (%rsi), %xmm0
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lmst
.Lmse:
    ret

    .section .rodata
    .align 32
.Lc6:
    .double 6.0, 6.0, 6.0, 6.0
