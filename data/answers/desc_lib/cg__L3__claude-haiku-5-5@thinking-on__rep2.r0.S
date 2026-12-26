/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned CG for the 3D 7-point Laplacian (Dirichlet, zero outside).
 * work layout: r = work[0..N), p = work[N..2N), Ap = work[2N..3N).
 *
 * Stack locals (relative to %rsp after prologue):
 *   0 nx, 8 ny, 16 nz, 24 N, 32 ny*nz, 40 iters remaining, 48 b, 56 x,
 *   64 r, 72 p, 80 q(Ap), 88 rr, 96 pAp, 104 phase flag
 */

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .text
    .globl cg
    .type cg, @function
cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $128, %rsp

    movq %rdi, 0(%rsp)          # nx
    movq %rsi, 8(%rsp)          # ny
    movq %rdx, 16(%rsp)         # nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 24(%rsp)         # N = nx*ny*nz
    movq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, 32(%rsp)         # ny*nz
    movq %rcx, 40(%rsp)         # iters
    movq %r8, 48(%rsp)          # b
    movq %r9, 56(%rsp)          # x

    movq 184(%rsp), %rax        # work (7th argument)
    movq %rax, 64(%rsp)         # r = work
    movq 24(%rsp), %rcx
    shlq $3, %rcx               # N*8 bytes per vector
    leaq (%rax,%rcx), %rdx
    movq %rdx, 72(%rsp)         # p = work + N
    leaq (%rdx,%rcx), %rdx
    movq %rdx, 80(%rsp)         # q = work + 2N

    movq $0, 88(%rsp)
    movq $0, 104(%rsp)          # phase 0: initial q = A x
    movq 56(%rsp), %r9          # src = x
    movq 80(%rsp), %r10         # dst = q
    jmp .Lapply

# ---------------------------------------------------------------
# apply: dst[idx] = (A src)[idx], src in %r9, dst in %r10
# ---------------------------------------------------------------
.Lapply:
    xorl %r8d, %r8d             # idx
    xorl %r12d, %r12d           # i
    xorl %r13d, %r13d           # j
    xorl %r14d, %r14d           # k
.Lapp_loop:
    movsd (%r9,%r8,8), %xmm0
    mulsd .Lsix(%rip), %xmm0

    # k-1
    testq %r14, %r14
    je .Lk_m
    subsd -8(%r9,%r8,8), %xmm0
.Lk_m:
    # k+1 (valid if k < nz-1); rax = nz
    movq 16(%rsp), %rax
    leaq -1(%rax), %rdx
    cmpq %rdx, %r14
    jae .Lk_p
    subsd 8(%r9,%r8,8), %xmm0
.Lk_p:
    # j-1 : idx - nz
    testq %r13, %r13
    je .Lj_m
    movq %r8, %rdx
    subq %rax, %rdx
    subsd (%r9,%rdx,8), %xmm0
.Lj_m:
    # j+1 : idx + nz (valid if j < ny-1)
    movq 8(%rsp), %rcx
    leaq -1(%rcx), %rcx
    cmpq %rcx, %r13
    jae .Lj_p
    movq %r8, %rdx
    addq %rax, %rdx
    subsd (%r9,%rdx,8), %xmm0
.Lj_p:
    # i-1 : idx - ny*nz
    testq %r12, %r12
    je .Li_m
    movq 32(%rsp), %rax
    movq %r8, %rdx
    subq %rax, %rdx
    subsd (%r9,%rdx,8), %xmm0
.Li_m:
    # i+1 : idx + ny*nz (valid if i < nx-1)
    movq 0(%rsp), %rcx
    leaq -1(%rcx), %rcx
    cmpq %rcx, %r12
    jae .Li_p
    movq 32(%rsp), %rax
    movq %r8, %rdx
    addq %rax, %rdx
    subsd (%r9,%rdx,8), %xmm0
.Li_p:
    movsd %xmm0, (%r10,%r8,8)

    # advance (i,j,k) and idx
    incq %r8
    incq %r14
    cmpq 16(%rsp), %r14
    jb .Ladv_done
    xorl %r14d, %r14d
    incq %r13
    cmpq 8(%rsp), %r13
    jb .Ladv_done
    xorl %r13d, %r13d
    incq %r12
.Ladv_done:
    cmpq 24(%rsp), %r8
    jb .Lapp_loop

    cmpq $0, 104(%rsp)
    jne .Lmv_after
    jmp .Linit_after

# ---------------------------------------------------------------
# r = b - q, p = r, rr = r.r
# ---------------------------------------------------------------
.Linit_after:
    movq 48(%rsp), %rax         # b
    movq 80(%rsp), %rcx         # q
    movq 64(%rsp), %rdx         # r
    movq 72(%rsp), %rsi         # p
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d
.Linit_loop:
    movsd (%rax,%r8,8), %xmm1
    subsd (%rcx,%r8,8), %xmm1
    movsd %xmm1, (%rdx,%r8,8)
    movsd %xmm1, (%rsi,%r8,8)
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    cmpq 24(%rsp), %r8
    jb .Linit_loop
    movsd %xmm0, 88(%rsp)
    jmp .Lmain_loop

# ---------------------------------------------------------------
# Main iteration
# ---------------------------------------------------------------
.Lmain_loop:
    cmpq $0, 40(%rsp)
    je .Lfinish
    movsd 88(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lfinish                 # r.r == 0: already converged exactly

    decq 40(%rsp)
    movq 72(%rsp), %r9          # src = p
    movq 80(%rsp), %r10         # dst = q = A p
    movq $1, 104(%rsp)          # phase 1
    jmp .Lapply

.Lmv_after:
    movq 72(%rsp), %rax         # p
    movq 80(%rsp), %rcx         # q
    # pAp = p . q
    xorpd %xmm0, %xmm0
    xorl %r8d, %r8d
.Lpap_loop:
    movsd (%rax,%r8,8), %xmm1
    mulsd (%rcx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    cmpq 24(%rsp), %r8
    jb .Lpap_loop
    movsd %xmm0, 96(%rsp)

    # alpha = rr / pAp  (in %xmm5)
    movsd 88(%rsp), %xmm5
    divsd 96(%rsp), %xmm5

    movq 56(%rsp), %rdx         # x
    movq 64(%rsp), %rsi         # r
    xorpd %xmm3, %xmm3          # rrnew accumulator
    xorl %r8d, %r8d
.Lupd_loop:
    movsd (%rax,%r8,8), %xmm1   # p
    mulsd %xmm5, %xmm1
    addsd (%rdx,%r8,8), %xmm1   # x += alpha p
    movsd %xmm1, (%rdx,%r8,8)
    movsd (%rcx,%r8,8), %xmm2   # q
    mulsd %xmm5, %xmm2
    movsd (%rsi,%r8,8), %xmm4   # r
    subsd %xmm2, %xmm4          # r -= alpha q
    movsd %xmm4, (%rsi,%r8,8)
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    incq %r8
    cmpq 24(%rsp), %r8
    jb .Lupd_loop

    # beta = rrnew / rr  (in %xmm6)
    movapd %xmm3, %xmm6
    divsd 88(%rsp), %xmm6
    movsd %xmm3, 88(%rsp)       # rr = rrnew

    # p = r + beta p
    xorl %r8d, %r8d
.Lp_loop:
    movsd (%rax,%r8,8), %xmm1
    mulsd %xmm6, %xmm1
    addsd (%rsi,%r8,8), %xmm1
    movsd %xmm1, (%rax,%r8,8)
    incq %r8
    cmpq 24(%rsp), %r8
    jb .Lp_loop

    jmp .Lmain_loop

# ---------------------------------------------------------------
.Lfinish:
    movsd 88(%rsp), %xmm0
    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
