/* double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient on an nx x ny x nz grid.
 * Scratch layout: work[0..n-1] = p, work[n..2n-1] = r, work[2n..3n-1] = q.
 * (u[i,j,k] is element (i*ny+j)*nz+k.)
 */

    .text
    .globl  cg

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp                   # locals: 0:nx 8:ny 16:nz 24:n 32:rr 40:alpha 48:beta

    # n = nx*ny*nz
    movq    %rdi, %rax
    imulq   %rsi, %rax
    imulq   %rdx, %rax
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rax, 24(%rsp)
    movq    112(%rsp), %r11             # work (7th argument on stack)
    movq    %r9,  %r12                  # r12 = x
    movq    %r8,  %rbp                  # rbp = b
    movq    %rcx, %rbx                  # rbx = iters
    movq    %r11, %r13                  # p = work
    leaq    (%r11,%rax,8), %r14         # r = work + n
    leaq    (%r14,%rax,8), %r15         # q = work + 2n

    # ---------------- q = A(x) ----------------
    movq    %r12, %rdi
    movq    %r15, %rsi
    movq    0(%rsp), %rdx
    movq    8(%rsp), %rcx
    movq    16(%rsp), %r8
    movq    24(%rsp), %r9
    call    A_apply

    # ---------------- r = b - q ; rr = sum(r*r) ----------------
    movq    24(%rsp), %rcx
    movq    %r14, %rdi                  # r
    movq    %r15, %rsi                  # q
    movq    %rbp, %rdx                  # b
    vxorpd  %ymm3, %ymm3, %ymm3         # vector accumulator
    vxorpd  %xmm9, %xmm9, %xmm9         # scalar accumulator
    movq    %rcx, %rax
    andq    $3, %rax
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lsetup_tail
.Lsetup_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm2         # b - q
    vmovupd %ymm2, (%rdi)
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lsetup_vec
.Lsetup_tail:
    testq   %rax, %rax
    je      .Lsetup_hsum
.Lsetup_tl:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%rdi)
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jne     .Lsetup_tl
.Lsetup_hsum:
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)             # rr

    # ---------------- p = r ----------------
    movq    24(%rsp), %rcx
    movq    %r13, %rdi
    movq    %r14, %rsi
    movq    %rcx, %rax
    andq    $3, %rax
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lcp_tail
.Lcp_vec:
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jne     .Lcp_vec
.Lcp_tail:
    testq   %rax, %rax
    je      .Lmain
.Lcp_tl:
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lcp_tl

    # ================= CG iterations =================
.Lmain:
    testq   %rbx, %rbx
    je      .Lret

    # ---- q = A(p) ----
    movq    %r13, %rdi
    movq    %r15, %rsi
    movq    0(%rsp), %rdx
    movq    8(%rsp), %rcx
    movq    16(%rsp), %r8
    movq    24(%rsp), %r9
    call    A_apply

    # ---- pq = p*q ----
    movq    24(%rsp), %rcx
    movq    %r13, %rsi                  # p
    movq    %r15, %rdi                  # q
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm9, %xmm9, %xmm9
    movq    %rcx, %rax
    andq    $3, %rax
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lpq_tail
.Lpq_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lpq_vec
.Lpq_tail:
    testq   %rax, %rax
    je      .Lpq_hsum
.Lpq_tl:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm9, %xmm9
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jne     .Lpq_tl
.Lpq_hsum:
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm9, %xmm0, %xmm0         # pq
    vmovsd  32(%rsp), %xmm1             # rr
    vdivsd  %xmm0, %xmm1, %xmm2         # alpha = rr / pq
    vmovsd  %xmm2, 40(%rsp)
    vbroadcastsd 40(%rsp), %ymm5

    # ---- x += alpha*p ; r -= alpha*q ; accumulate rr_new ----
    movq    24(%rsp), %rcx
    movq    %r13, %rsi                  # p
    movq    %r12, %rdi                  # x
    movq    %r14, %rdx                  # r
    movq    %r15, %r10                  # q
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %xmm9, %xmm9, %xmm9
    vmovsd  40(%rsp), %xmm4             # alpha (scalar)
    movq    %rcx, %rax
    andq    $3, %rax
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lupd_tail
.Lupd_vec:
    vmovupd (%rsi), %ymm0               # p
    vmovupd (%r10), %ymm1               # q
    vmovupd (%rdx), %ymm2               # r
    vmovupd (%rdi), %ymm3               # x
    vmulpd  %ymm5, %ymm0, %ymm0         # alpha*p
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)               # x += alpha*p
    vmulpd  %ymm5, %ymm1, %ymm1         # alpha*q
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)               # r -= alpha*q
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rdx
    addq    $32, %r10
    decq    %rcx
    jne     .Lupd_vec
.Lupd_tail:
    testq   %rax, %rax
    je      .Lupd_done
.Lupd_tl:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%r10), %xmm1
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    vmulsd  %xmm4, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rax
    jne     .Lupd_tl
.Lupd_done:
    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm6, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm9, %xmm0, %xmm0         # rr_new
    vmovsd  32(%rsp), %xmm1             # old rr
    vdivsd  %xmm1, %xmm0, %xmm2         # beta = rr_new / rr
    vmovsd  %xmm2, 48(%rsp)
    vmovsd  %xmm0, 32(%rsp)             # rr = rr_new
    vbroadcastsd 48(%rsp), %ymm7

    # ---- p = r + beta*p ----
    movq    24(%rsp), %rcx
    movq    %r13, %rsi                  # p
    movq    %r14, %rdx                  # r
    movq    %rcx, %rax
    andq    $3, %rax
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lp_tail
.Lp_vec:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lp_vec
.Lp_tail:
    testq   %rax, %rax
    je      .Lp_done
.Lp_tl:
    vmovsd  (%rsi), %xmm0
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jne     .Lp_tl
.Lp_done:
    decq    %rbx
    jne     .Lmain

.Lret:
    vmovsd  32(%rsp), %xmm0
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ------------------------------------------------------------------
 * A_apply: out = A(u)
 *   %rdi = u, %rsi = out, %rdx = nx, %rcx = ny, %r8 = nz, %r9 = n
 * Preserves r12-r15, rbp, rbx (callee-saved).  u and out never overlap.
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, all xmm/ymm.
 * Processed in three stages:
 *   stage A: out = 6u - (k-direction neighbours)      (per row over k)
 *   stage B: out -= j-direction neighbours            (per row)
 *   stage C: out -= i-direction neighbours            (per plane)
 * ------------------------------------------------------------------ */
A_apply:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    movq    %rdi, %r12                  # u
    movq    %rsi, %r13                  # out
    movq    %rdx, %r14                  # nx
    movq    %rcx, %r15                  # ny
    movq    %r8,  %rbx                  # nz
    movq    %rcx, %rbp
    imulq   %r8,  %rbp                  # m = ny*nz (plane size)
    vbroadcastsd .Lsix(%rip), %ymm6

    cmpq    $1, %rbx
    je      .LstgA_one                  # nz == 1: no k-neighbours

    # ------------- stage A (nz >= 2) -------------
    xorq    %r10, %r10                  # i = 0
.LA_plane:
    cmpq    %r14, %r10
    jae     .LstageB_start
    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r12,%rax,8), %r11         # up  = u   + i*m
    leaq    (%r13,%rax,8), %r9          # op  = out + i*m
    xorq    %rcx, %rcx                  # j = 0
.LA_row:
    cmpq    %r15, %rcx
    jae     .LA_plane_next
    movq    %rcx, %rax
    imulq   %rbx, %rax                  # j*nz
    leaq    (%r11,%rax,8), %rdi         # uR
    leaq    (%r9,%rax,8),  %rsi         # oR
    # boundary k = 0: 6u[0] - u[1]
    vmovsd  (%rdi), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1         # 2u
    vaddsd  %xmm0, %xmm1, %xmm2         # 3u
    vaddsd  %xmm2, %xmm2, %xmm2         # 6u
    vsubsd  8(%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
    # boundary k = nz-1: 6u[nz-1] - u[nz-2]
    movq    %rbx, %rax
    shlq    $3, %rax                    # nz*8
    movq    %rax, %rdx
    subq    $16, %rdx                   # (nz-2)*8
    vmovsd  -8(%rdi,%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm2, %xmm2
    vsubsd  (%rdi,%rdx), %xmm2, %xmm2
    vmovsd  %xmm2, -8(%rsi,%rax)
    # interior k = 1 .. nz-2
    xorq    %r8, %r8                    # byte offset into row
    movq    %rbx, %rax
    subq    $2, %rax                    # interior count
    movq    %rax, %rdx
    shrq    $2, %rdx
    andq    $3, %rax
    testq   %rdx, %rdx
    je      .LA_itail
.LA_ivec:
    vmovupd (%rdi,%r8), %ymm0           # u[k-1..k+2]
    vmovupd 8(%rdi,%r8), %ymm1          # u[k..k+3]
    vmovupd 16(%rdi,%r8), %ymm2         # u[k+1..k+4]
    vaddpd  %ymm2, %ymm0, %ymm0         # u[k-1]+u[k+1]
    vmulpd  %ymm6, %ymm1, %ymm1         # 6u
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 8(%rsi,%r8)
    addq    $32, %r8
    decq    %rdx
    jne     .LA_ivec
.LA_itail:
    testq   %rax, %rax
    je      .LA_idone
.LA_itl:
    vmovsd  8(%rdi,%r8), %xmm1          # u[k]
    vaddsd  %xmm1, %xmm1, %xmm0         # 2u
    vaddsd  %xmm1, %xmm0, %xmm2         # 3u
    vaddsd  %xmm2, %xmm2, %xmm2         # 6u
    vsubsd  (%rdi,%r8), %xmm2, %xmm2    # -u[k-1]
    vsubsd  16(%rdi,%r8), %xmm2, %xmm2  # -u[k+1]
    vmovsd  %xmm2, 8(%rsi,%r8)
    addq    $8, %r8
    decq    %rax
    jne     .LA_itl
.LA_idone:
    incq    %rcx
    jmp     .LA_row
.LA_plane_next:
    incq    %r10
    jmp     .LA_plane

    # ------------- stage A (nz == 1): out = 6u over all n -------------
.LstgA_one:
    movq    %r9, %rcx                   # n
    movq    %r12, %rdi
    movq    %r13, %rsi
    movq    %rcx, %rax
    andq    $3, %rax
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lone_tail
.Lone_vec:
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jne     .Lone_vec
.Lone_tail:
    testq   %rax, %rax
    je      .LstageB_start
.Lone_tl:
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Lone_tl

    # ------------- stage B: subtract j-direction neighbours -------------
.LstageB_start:
    cmpq    $1, %r15
    je      .LstageC_start              # ny == 1
    xorq    %r10, %r10                  # i = 0
.LB_plane:
    cmpq    %r14, %r10
    jae     .LstageC_start
    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r12,%rax,8), %r11         # up plane
    leaq    (%r13,%rax,8), %r9          # op plane
    movq    %rbx, %rdx
    shlq    $3, %rdx                    # stride (nz*8 bytes)
    # row 0 : op[row0] -= up[row1]
    movq    %r9, %rdi
    leaq    (%r11,%rdx), %rsi
    movq    %rbx, %rax
    call    Lsub1
    # middle rows j = 1 .. ny-2
    movq    %r15, %rcx
    subq    $2, %rcx
    jle     .LB_last
    movq    %rdx, %r9                   # joff = stride (row j=1)
.LB_mid:
    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax,8), %rdi
    addq    %r9, %rdi                   # op row j
    leaq    (%r12,%rax,8), %rsi
    addq    %r9, %rsi
    subq    %rdx, %rsi                  # up row j-1
    movq    %rbx, %rax
    call    Lsub1
    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax,8), %rdi
    addq    %r9, %rdi                   # op row j
    leaq    (%r12,%rax,8), %rsi
    addq    %r9, %rsi
    addq    %rdx, %rsi                  # up row j+1
    movq    %rbx, %rax
    call    Lsub1
    addq    %rdx, %r9
    decq    %rcx
    jne     .LB_mid
.LB_last:
    # row ny-1 : op[row ny-1] -= up[row ny-2]
    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax,8), %rdi
    movq    %r15, %rax
    decq    %rax
    imulq   %rdx, %rax
    addq    %rax, %rdi                  # op + (ny-1)*stride
    movq    %r10, %rax
    imulq   %rbp, %rax
    leaq    (%r12,%rax,8), %rsi
    movq    %r15, %rax
    subq    $2, %rax
    imulq   %rdx, %rax
    addq    %rax, %rsi                  # up + (ny-2)*stride
    movq    %rbx, %rax
    call    Lsub1
    incq    %r10
    jmp     .LB_plane

    # ------------- stage C: subtract i-direction neighbours -------------
.LstageC_start:
    cmpq    $1, %r14
    je      .LA_done                    # nx == 1
    # plane 0 : op[plane0] -= u[plane1]
    movq    %r13, %rdi
    leaq    (%r12,%rbp,8), %rsi
    movq    %rbp, %rax
    call    Lsub1
    movq    %rbp, %r9
    shlq    $3, %r9                     # plane stride (bytes)
    cmpq    $2, %r14
    jle     .LC_last
    movq    %r14, %rcx
    subq    $2, %rcx                    # interior planes
    movq    %r9, %r10                   # byte offset of plane p=1
.LC_mid:
    movq    %r13, %rdi
    addq    %r10, %rdi
    leaq    (%r12,%r10), %rsi
    subq    %r9, %rsi                   # plane p-1
    movq    %rbp, %rax
    call    Lsub1
    movq    %r13, %rdi
    addq    %r10, %rdi
    leaq    (%r12,%r10), %rsi
    addq    %r9, %rsi                   # plane p+1
    movq    %rbp, %rax
    call    Lsub1
    addq    %r9, %r10
    decq    %rcx
    jne     .LC_mid
.LC_last:
    # plane nx-1 : op[plane nx-1] -= u[plane nx-2]
    movq    %r14, %rax
    decq    %rax
    imulq   %r9, %rax
    leaq    (%r13,%rax), %rdi
    subq    %r9, %rax
    leaq    (%r12,%rax), %rsi
    movq    %rbp, %rax
    call    Lsub1
.LA_done:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* Lsub1: dst[i] -= src[i], i = 0..count-1
 *   %rdi = dst, %rsi = src, %rax = count
 * Preserves rcx, rdx, r9, r10, rbx, rbp, r12-r15.
 * Clobbers rdi, rsi, rax, r11, xmm0, xmm1. */
Lsub1:
    movq    %rax, %r11
    shrq    $2, %r11
    andq    $3, %rax
    testq   %r11, %r11
    je      .Ls1tail
.Ls1vec:
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %r11
    jne     .Ls1vec
.Ls1tail:
    testq   %rax, %rax
    je      .Ls1done
.Ls1tl:
    vmovsd  (%rdi), %xmm0
    vsubsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jne     .Ls1tl
.Ls1done:
    ret

    .section .rodata
    .p2align 4
.Lsix:
    .double 6.0
    .double 6.0
    .double 6.0
    .double 6.0
