# --------------------------------------------------------------------------
# cg - unpreconditioned conjugate gradient for the 3D 7-point Laplacian.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work);
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI, no external calls.
# Uses SSE2 / AVX / AVX2 only (no AVX-512), no calls at all.
#
# work layout, N = nx*ny*nz:
#     work[0   .. N )  residual r
#     work[N   .. 2N)  search direction p
#     work[2N  .. 3N)  matrix-vector product A p
#
# Stack frame slots (offsets from %rsp after the prologue):
#     0    iters counter
#     16   N
#     24   r        (pointer)
#     32   p        (pointer)
#     40   Ap       (pointer)
#     48   i-stride in bytes  = ny*nz*8
#     56   j-stride in bytes  = nz*8
#     64   apply: source base pointer
#     72   apply: destination base pointer
#     80   nx-1
#     88   ny-1
#     96   scratch (row diagonal, broadcast source)
#     104  r.r
#     112  alpha / beta
#
# --------------------------------------------------------------------------
# APPLY macro:  dst = A src   over the whole nx*ny*nz grid.
#
# Uses the "self pointer" trick for neighbours that lie outside the grid:
# such neighbour slots point back at the point itself and the diagonal is
# increased by one per missing neighbour, so that the missing neighbour
# contributes exactly zero.  k direction boundaries are handled by scalar
# code for the first and last element of every row.
#
# in:   r12 = nx, r13 = ny, r14 = nz
#       48(%rsp) = i-stride bytes, 56(%rsp) = j-stride bytes
#       80(%rsp) = nx-1,        88(%rsp) = ny-1
#       64(%rsp) = src base,    72(%rsp) = dst base
# clobbers: rax, r8, r9, r10, r11, rdi, rsi, rdx, rcx, r15, ymm0-ymm8
# --------------------------------------------------------------------------
    .macro APPLY
    xorq  %r9, %r9                      # i = 0
    xorq  %rax, %rax                    # row byte offset = 0
0:                                      # ---- i loop ----
    xorq  %r8, %r8                      # j = 0
9:                                      # ---- j / row loop ----
    movq  64(%rsp), %r10
    addq  %rax, %r10                    # u = src + off
    movq  72(%rsp), %r11
    addq  %rax, %r11                    # o = dst + off

    movq  %r10, %rdi                    # neighbour pointers start as "self"
    movq  %r10, %rsi
    movq  %r10, %rdx
    movq  %r10, %rcx
    xorl  %r15d, %r15d                  # c = number of missing i/j neighbours

    # ---- i-1 ----
    testq %r9, %r9
    je    1f
    subq  48(%rsp), %rdi
    jmp   2f
1:  incl  %r15d
2:  # ---- i+1 ----
    cmpq  80(%rsp), %r9
    je    1f
    addq  48(%rsp), %rsi
    jmp   2f
1:  incl  %r15d
2:  # ---- j-1 ----
    testq %r8, %r8
    je    1f
    subq  56(%rsp), %rdx
    jmp   2f
1:  incl  %r15d
2:  # ---- j+1 ----
    cmpq  88(%rsp), %r8
    je    1f
    addq  56(%rsp), %rcx
    jmp   2f
1:  incl  %r15d
2:  # diagonal = 6 + c
    leaq  6(%r15), %r15
    vcvtsi2sdl %r15d, %xmm7, %xmm7
    vmovsd %xmm7, 96(%rsp)
    vbroadcastsd 96(%rsp), %ymm8

    # ---------------- first element k = 0 ----------------
    vmovsd  0(%r10), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    cmpq    $2, %r14
    jb      3f                          # nz == 1 -> no right neighbour
    vmovsd  8(%r10), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
3:  vmovsd  0(%rdi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rsi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rcx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r11)

    # ---------------- last element k = nz-1 ----------------
    cmpq    $2, %r14
    jb      7f
    vmovsd  -8(%r10,%r14,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  -16(%r10,%r14,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -8(%rdi,%r14,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -8(%rsi,%r14,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -8(%rdx,%r14,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  -8(%rcx,%r14,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, -8(%r11,%r14,8)
7:
    # ---------------- middle part k = 1 .. nz-2 ----------------
    movq    %r14, %r15
    subq    $2, %r15
    jle     8f                          # nothing in the middle
    addq    $8, %r10                    # point everything at k = 1
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r11
    cmpq    $4, %r15
    jb      6f
5:  # ---- vector chunk of 4 points ----
    vmovupd 0(%r10), %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd -8(%r10), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10), %ymm2
    vsubpd  %ymm2, %ymm0, %ymm0
    vmovupd 0(%rdi), %ymm3
    vsubpd  %ymm3, %ymm0, %ymm0
    vmovupd 0(%rsi), %ymm4
    vsubpd  %ymm4, %ymm0, %ymm0
    vmovupd 0(%rdx), %ymm5
    vsubpd  %ymm5, %ymm0, %ymm0
    vmovupd 0(%rcx), %ymm6
    vsubpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r11)
    addq    $32, %r10
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %r11
    subq    $4, %r15
    cmpq    $4, %r15
    jae     5b
6:  testq   %r15, %r15
    jz      8f
4:  # ---- scalar remainder of the middle ----
    vmovsd  0(%r10), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  -8(%r10), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r10), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rdi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rsi), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rcx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r11)
    addq    $8, %r10
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r11
    decq    %r15
    jnz     4b
8:
    # ---- next row ----
    addq    56(%rsp), %rax
    incq    %r8
    cmpq    %r13, %r8
    jb      9b
    incq    %r9
    cmpq    %r12, %r9
    jb      0b
    .endm

# --------------------------------------------------------------------------
    .text
    .p2align 4
    .globl cg
    .type cg, @function
cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    # ---- arguments ----
    movq    %rdi, %r12                  # nx
    movq    %rsi, %r13                  # ny
    movq    %rdx, %r14                  # nz
    movq    %rcx, 0(%rsp)               # iters
    movq    %r8, %rbx                   # b
    movq    %r9, %rbp                   # x
    movq    184(%rsp), %rax             # work   (7th argument)
    movq    %rax, 8(%rsp)

    # ---- N = nx*ny*nz ----
    movq    %r12, %rax
    imulq   %r13, %rax
    imulq   %r14, %rax
    movq    %rax, 16(%rsp)              # N

    # ---- r / p / Ap pointers ----
    leaq    (,%rax,8), %rdx             # 8N bytes
    movq    8(%rsp), %rcx
    movq    %rcx, 24(%rsp)              # r  = work
    leaq    (%rcx,%rdx), %r8
    movq    %r8, 32(%rsp)               # p  = work + 8N
    leaq    (%r8,%rdx), %r9
    movq    %r9, 40(%rsp)               # Ap = work + 16N

    # ---- strides ----
    leaq    (,%r14,8), %rdx
    movq    %rdx, 56(%rsp)              # j-stride bytes = nz*8
    movq    %r13, %rdx
    imulq   %r14, %rdx
    leaq    (,%rdx,8), %rdx
    movq    %rdx, 48(%rsp)              # i-stride bytes = ny*nz*8

    leaq    -1(%r12), %rdx
    movq    %rdx, 80(%rsp)              # nx-1
    leaq    -1(%r13), %rdx
    movq    %rdx, 88(%rsp)              # ny-1

    # -------------------------------------------------------------------------
    # Ap = A x   (into scratch Ap), needed for the initial residual
    # -------------------------------------------------------------------------
    movq    %rbp, 64(%rsp)              # src = x
    movq    40(%rsp), %rax
    movq    %rax, 72(%rsp)              # dst = Ap
    APPLY

    # -------------------------------------------------------------------------
    # r = p = b - A x ,  rr = r.r
    # -------------------------------------------------------------------------
    movq    16(%rsp), %rax              # N
    movq    %rbx, %rsi                  # b
    movq    40(%rsp), %rdx              # Ap
    movq    24(%rsp), %rcx              # r
    movq    32(%rsp), %r8               # p
    vpxor   %ymm4, %ymm4, %ymm4         # vector accumulator
    vpxor   %ymm7, %ymm7, %xmm7         # scalar accumulator
    movq    %rax, %rdi
    shrq    $2, %rdi
    jz      .Lres_tail
.Lres_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    vmovupd %ymm0, (%r8)
    vmulpd  %ymm0, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %r8
    decq    %rdi
    jnz     .Lres_vec
.Lres_tail:
    movq    %rax, %rdi
    andq    $3, %rdi
    jz      .Lres_end
.Lres_seq:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    vmovsd  %xmm0, (%r8)
    vmulsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdi
    jnz     .Lres_seq
.Lres_end:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm0
    vmovsd  %xmm0, 104(%rsp)            # rr

    # -------------------------------------------------------------------------
    # main CG iteration
    # -------------------------------------------------------------------------
    movq    0(%rsp), %rax
    testq   %rax, %rax
    jz      .Ldone

.Liter:
    # ---- Ap = A p ---------------------------------------------------------
    movq    32(%rsp), %rax
    movq    %rax, 64(%rsp)              # src = p
    movq    40(%rsp), %rax
    movq    %rax, 72(%rsp)              # dst = Ap
    APPLY

    # ---- denom = p . (A p) ------------------------------------------------
    movq    16(%rsp), %rax              # N
    movq    32(%rsp), %rsi              # p
    movq    40(%rsp), %rdx              # Ap
    vpxor   %ymm4, %ymm4, %ymm4
    vpxor   %ymm7, %ymm7, %xmm7
    movq    %rax, %rdi
    shrq    $2, %rdi
    jz      .Ldot_tail
.Ldot_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jnz     .Ldot_vec
.Ldot_tail:
    movq    %rax, %rdi
    andq    $3, %rdi
    jz      .Ldot_end
.Ldot_seq:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ldot_seq
.Ldot_end:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm0         # xmm0 = denom

    # ---- alpha = rr / denom  (alpha = 0 if denom == 0) ---------------------
    vmovsd  104(%rsp), %xmm1            # rr (old)
    vmovsd  %xmm1, %xmm10, %xmm10       # keep old rr for beta
    vpxor   %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm0
    je      .Lzero_alpha
    vdivsd  %xmm0, %xmm1, %xmm2         # alpha = rr / denom
.Lzero_alpha:
    vmovsd  %xmm2, 112(%rsp)            # alpha

    # ---- x += alpha p ; r -= alpha Ap ; newrr = r.r ------------------------
    vbroadcastsd 112(%rsp), %ymm9       # alpha
    movq    16(%rsp), %rax
    movq    %rbp, %rsi                  # x
    movq    32(%rsp), %rdx              # p
    movq    24(%rsp), %rcx              # r
    movq    40(%rsp), %r8               # Ap
    vpxor   %ymm4, %ymm4, %ymm4
    vpxor   %ymm7, %ymm7, %xmm7
    movq    %rax, %rdi
    shrq    $2, %rdi
    jz      .Lupd_tail
.Lupd_vec:
    vmovupd (%rdx), %ymm0               # p
    vmulpd  %ymm9, %ymm0, %ymm1         # alpha*p
    vmovupd (%rsi), %ymm2               # x
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    vmovupd (%r8), %ymm3                # Ap
    vmulpd  %ymm9, %ymm3, %ymm3         # alpha*Ap
    vmovupd (%rcx), %ymm2               # r
    vsubpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    vmulpd  %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %r8
    decq    %rdi
    jnz     .Lupd_vec
.Lupd_tail:
    movq    %rax, %rdi
    andq    $3, %rdi
    jz      .Lupd_end
.Lupd_seq:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm1
    vmovsd  (%rsi), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    vmovsd  (%r8), %xmm3
    vmulsd  %xmm9, %xmm3, %xmm3
    vmovsd  (%rcx), %xmm2
    vsubsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    vmulsd  %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdi
    jnz     .Lupd_seq
.Lupd_end:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %ymm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm0         # xmm0 = new r.r

    # ---- beta = new r.r / old r.r  (beta = 0 if old r.r == 0) -------------
    vpxor   %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm10
    je      .Lzero_beta
    vdivsd  %xmm10, %xmm0, %xmm2        # beta = newrr / oldrr
.Lzero_beta:
    vmovsd  %xmm2, 112(%rsp)            # beta
    vmovsd  %xmm0, 104(%rsp)            # rr = new r.r

    # ---- p = r + beta p ---------------------------------------------------
    vbroadcastsd 112(%rsp), %ymm9       # beta
    movq    16(%rsp), %rax
    movq    24(%rsp), %rsi              # r
    movq    32(%rsp), %rdx              # p
    movq    %rax, %rdi
    shrq    $2, %rdi
    jz      .Lpdt_tail
.Lpdt_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rdi
    jnz     .Lpdt_vec
.Lpdt_tail:
    movq    %rax, %rdi
    andq    $3, %rdi
    jz      .Lpdt_end
.Lpdt_seq:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lpdt_seq
.Lpdt_end:

    # ---- next iteration ---------------------------------------------------
    decq    0(%rsp)
    jnz     .Liter

.Ldone:
    vmovsd  104(%rsp), %xmm0            # return final r.r
    vzeroupper
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
