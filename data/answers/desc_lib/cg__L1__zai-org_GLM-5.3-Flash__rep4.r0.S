# cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#
# Conjugate gradient on an nx x ny x nz grid with the 7-point stencil
#   A(u)[i,j,k] = 6u - u[i-1] - u[i+1] - u[j-1] - u[j+1] - u[k-1] - u[k+1]
# (out-of-grid neighbours omitted).  work is used as scratch:
#   r = work,  p = work + n,  q = work + 2n      (n = nx*ny*nz)
#
# Stack frame (after prologue):   0:nz  8:ny  16:nx  24:nx-1  32:ny-1
#                                 40:nz-1  48:loop counter  56:alpha  64:beta

    .section .rodata
    .p2align 3
.LC6:
    .double 6.0

    .text
    .p2align 4
    .globl cg
    .type  cg, @function

# ---------------------------------------------------------------------------
# SB: apply stencil at one point.  k in %rcx, source row in %r11 (6*u source),
# destination row in %rdi.  Row flags come from %rsi (i) and %rdx (j).
# Result stored to destination, src*val accumulated into %xmm13.
# ---------------------------------------------------------------------------
.macro SB
    vmovsd (%r11,%rcx,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm1          # val = 6*s
    # neighbour in i-1 (exists iff i > 0)
    testq %rsi, %rsi
    je .Ls1_\@
    leaq (%r11,%rcx,8), %rax
    subq %r8, %rax
    vsubsd (%rax), %xmm1, %xmm1
.Ls1_\@:
    # neighbour in i+1 (exists iff i < nx-1)
    cmpq 24(%rsp), %rsi
    je .Ls2_\@
    leaq (%r11,%rcx,8), %rax
    addq %r8, %rax
    vsubsd (%rax), %xmm1, %xmm1
.Ls2_\@:
    # neighbour in j-1 (exists iff j > 0)
    testq %rdx, %rdx
    je .Ls3_\@
    leaq (%r11,%rcx,8), %rax
    subq %r10, %rax
    vsubsd (%rax), %xmm1, %xmm1
.Ls3_\@:
    # neighbour in j+1 (exists iff j < ny-1)
    cmpq 32(%rsp), %rdx
    je .Ls4_\@
    leaq (%r11,%rcx,8), %rax
    addq %r10, %rax
    vsubsd (%rax), %xmm1, %xmm1
.Ls4_\@:
    # neighbour in k-1 (exists iff k > 0)
    testq %rcx, %rcx
    je .Ls5_\@
    vsubsd -8(%r11,%rcx,8), %xmm1, %xmm1
.Ls5_\@:
    # neighbour in k+1 (exists iff k < nz-1)
    cmpq 40(%rsp), %rcx
    je .Ls6_\@
    vsubsd 8(%r11,%rcx,8), %xmm1, %xmm1
.Ls6_\@:
    vmulsd %xmm0, %xmm1, %xmm2
    vaddsd %xmm2, %xmm13, %xmm13        # dot accumulator += s*val
    vmovsd %xmm1, (%rdi,%rcx,8)
.endm

# ---------------------------------------------------------------------------
# APPLY src, dst :  dst <- A(src) row by row;  src*dst accumulated into %ymm14
# (vector part) and %xmm13 (scalar part).  Fully vectorised over k on rows that
# are interior in i and j; all edges and boundary rows handled scalar.
# clobbers: rax rcx rdx rsi rdi r8 r9 r10 r11, ymm0-2, xmm0-2, ymm14, xmm13
# ---------------------------------------------------------------------------
.macro APPLY src, dst
    movq \src, %r11
    movq \dst, %rdi
    movq %r12, %r8
    shlq $3, %r8                        # r8 = i-stride in bytes
    movq 0(%rsp), %r10
    shlq $3, %r10                       # r10 = j-stride in bytes
    xorl %esi, %esi                     # i = 0
    xorl %edx, %edx                     # j = 0
.Lar\@:
    xorl %ecx, %ecx
    SB                                  # k = 0
    # fast path? (1 <= i <= nx-2 and 1 <= j <= ny-2)
    testq %rsi, %rsi
    je .Lnf\@
    cmpq 24(%rsp), %rsi
    je .Lnf\@
    testq %rdx, %rdx
    je .Lnf\@
    cmpq 32(%rsp), %rdx
    je .Lnf\@
    # number of 4-wide vectors with all lanes strictly interior in k:
    # k0 in {1,5,9,...}, k0+3 <= nz-2  ->  count = (nz-2)/4
    movq 0(%rsp), %rax
    subq $6, %rax
    js .Lnf\@                           # nz < 6 : no vectors
    shrq $2, %rax
    incq %rax
    movq %rax, 48(%rsp)
    movq $1, %rcx
.Lvl\@:
    leaq (%r11,%rcx,8), %rax
    vmovupd (%rax), %ymm0               # src[k0 .. k0+3]
    vmulpd %ymm15, %ymm0, %ymm1         # 6*p
    vsubpd -8(%rax), %ymm1, %ymm1       # k-1 neighbour
    vsubpd 8(%rax), %ymm1, %ymm1        # k+1 neighbour
    movq %rax, %r9
    subq %r10, %r9
    vsubpd (%r9), %ymm1, %ymm1          # j-1 neighbour row
    movq %rax, %r9
    addq %r10, %r9
    vsubpd (%r9), %ymm1, %ymm1          # j+1 neighbour row
    movq %rax, %r9
    subq %r8, %r9
    vsubpd (%r9), %ymm1, %ymm1          # i-1 neighbour row
    movq %rax, %r9
    addq %r8, %r9
    vsubpd (%r9), %ymm1, %ymm1          # i+1 neighbour row
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm14, %ymm14        # dot += src*val
    vmovupd %ymm1, (%rdi,%rcx,8)
    addq $4, %rcx
    decq 48(%rsp)
    jnz .Lvl\@
    jmp .Lrem\@
.Lnf\@:
    movq $1, %rcx                       # scalar interior starts at k = 1
.Lrem\@:
    # scalar remainder: k = rcx .. nz-2
    movq 0(%rsp), %rax
    subq $1, %rax
    subq %rcx, %rax
    jle .Llast\@
    movq %rax, 48(%rsp)
.Lil\@:
    SB
    incq %rcx
    decq 48(%rsp)
    jnz .Lil\@
.Llast\@:
    # last point k = nz-1 (skip if nz == 1, already done as k = 0)
    movq 0(%rsp), %rax
    subq $1, %rax
    jz .Lrd\@
    movq %rax, %rcx
    SB
.Lrd\@:
    # advance to next j row
    incq %rdx
    cmpq 8(%rsp), %rdx
    jl .Ljn\@
    # j loop finished: next i row, reset j = 0
    incq %rsi
    cmpq 16(%rsp), %rsi
    jge .Lad\@
    movq 8(%rsp), %rax
    decq %rax
    imulq %r10, %rax
    negq %rax
    addq %r8, %rax                      # i-stride - (ny-1)*j-stride
    addq %rax, %r11
    addq %rax, %rdi
    xorl %edx, %edx
    jmp .Lar\@
.Ljn\@:
    addq %r10, %r11
    addq %r10, %rdi
    jmp .Lar\@
.Lad\@:
.endm

# ---------------------------------------------------------------------------
    .p2align 4
cg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $88, %rsp

    movq %rdx, 0(%rsp)                  # nz
    movq %rsi, 8(%rsp)                  # ny
    movq %rdi, 16(%rsp)                 # nx
    movq %rdi, 24(%rsp)
    decq 24(%rsp)                       # nx-1
    movq %rsi, 32(%rsp)
    decq 32(%rsp)                       # ny-1
    movq %rdx, 40(%rsp)
    decq 40(%rsp)                       # nz-1

    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, %r13                     # r13 = n = nx*ny*nz

    movq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, %r12                     # r12 = i-stride (ny*nz)

    movq %r9,  %r15                     # x
    movq %rcx, %rbx                     # iters
    movq %r8,  %r14                     # b
    movq 144(%rsp), %rbp                # work

    vbroadcastsd .LC6(%rip), %ymm15     # 6.0 broadcast

    # ---------------- q = A(x) ----------------
    vxorpd %ymm14, %ymm14, %ymm14
    vxorpd %xmm13, %xmm13, %xmm13
    leaq (%rbp,%r13,8), %rax
    leaq (%rax,%r13,8), %rax            # work + 2n  (q area, temporary)
    APPLY %r15, %rax

    # ---------------- r = b - q ;  p = r ;  rr = r.r ----------------
    leaq (%rbp,%r13,8), %r9             # p = work + n
    leaq (%r9,%r13,8), %r10             # q = work + 2n
    movq %rbp, %r11                     # r = work
    vxorpd %ymm14, %ymm14, %ymm14
    vxorpd %xmm13, %xmm13, %xmm13
    movq %r13, %rdx
    xorl %ecx, %ecx
.Lal_v:
    leaq 4(%rcx), %rax
    cmpq %rdx, %rax
    ja .Lal_t
    vmovupd (%r14,%rcx,8), %ymm0        # b
    vsubpd (%r10,%rcx,8), %ymm0, %ymm0  # r = b - A(x)
    vmulpd %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm14, %ymm14        # rr += r*r
    vmovupd %ymm0, (%r11,%rcx,8)        # store r
    vmovupd %ymm0, (%r9,%rcx,8)         # p = r
    addq $4, %rcx
    jmp .Lal_v
.Lal_t:
    cmpq %rdx, %rcx
    jae .Lal_d
    vmovsd (%r14,%rcx,8), %xmm0
    vsubsd (%r10,%rcx,8), %xmm0, %xmm0
    vmulsd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm13, %xmm13
    vmovsd %xmm0, (%r11,%rcx,8)
    vmovsd %xmm0, (%r9,%rcx,8)
    incq %rcx
    jmp .Lal_t
.Lal_d:
    vextractf128 $1, %ymm14, %xmm0
    vaddpd %xmm0, %xmm14, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm8
    vaddsd %xmm13, %xmm8, %xmm8         # xmm8 = rr

    testq %rbx, %rbx
    je .Lfin

    .p2align 4
.Lit:
    # ---------------- q = A(p) ;  pq = p.q ----------------
    leaq (%rbp,%r13,8), %r11            # p
    leaq (%r11,%r13,8), %rax            # q = work + 2n
    vxorpd %ymm14, %ymm14, %ymm14
    vxorpd %xmm13, %xmm13, %xmm13
    APPLY %r11, %rax
    vextractf128 $1, %ymm14, %xmm0
    vaddpd %xmm0, %xmm14, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm12
    vaddsd %xmm13, %xmm12, %xmm12       # xmm12 = pq
    # alpha = rr / pq
    vdivsd %xmm12, %xmm8, %xmm10
    vmovsd %xmm10, 56(%rsp)
    vbroadcastsd 56(%rsp), %ymm10

    # ---------------- x += alpha*p ;  r -= alpha*q ;  rr_new = r.r ------
    movq %r15, %r8                      # x
    leaq (%rbp,%r13,8), %r9             # p
    leaq (%r9,%r13,8), %r10             # q
    movq %rbp, %r11                     # r
    vxorpd %ymm14, %ymm14, %ymm14
    vxorpd %xmm13, %xmm13, %xmm13
    movq %r13, %rdx
    xorl %ecx, %ecx
.Lbi_v:
    leaq 4(%rcx), %rax
    cmpq %rdx, %rax
    ja .Lbi_t
    vmovupd (%r9,%rcx,8), %ymm0         # p
    vmulpd %ymm10, %ymm0, %ymm1         # alpha*p
    vaddpd (%r8,%rcx,8), %ymm1, %ymm1   # + x
    vmovupd %ymm1, (%r8,%rcx,8)         # x += alpha*p
    vmovupd (%r11,%rcx,8), %ymm2        # r
    vmovupd (%r10,%rcx,8), %ymm3        # q
    vmulpd %ymm10, %ymm3, %ymm3         # alpha*q
    vsubpd %ymm3, %ymm2, %ymm2          # r - alpha*q
    vmulpd %ymm2, %ymm2, %ymm4
    vaddpd %ymm4, %ymm14, %ymm14        # rr_new += r*r
    vmovupd %ymm2, (%r11,%rcx,8)        # store r
    addq $4, %rcx
    jmp .Lbi_v
.Lbi_t:
    cmpq %rdx, %rcx
    jae .Lbi_d
    vmovsd (%r9,%rcx,8), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vaddsd (%r8,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rcx,8)
    vmovsd (%r11,%rcx,8), %xmm2
    vmovsd (%r10,%rcx,8), %xmm1
    vmulsd %xmm10, %xmm1, %xmm1
    vsubsd %xmm1, %xmm2, %xmm2
    vmulsd %xmm2, %xmm2, %xmm1
    vaddsd %xmm1, %xmm13, %xmm13
    vmovsd %xmm2, (%r11,%rcx,8)
    incq %rcx
    jmp .Lbi_t
.Lbi_d:
    vextractf128 $1, %ymm14, %xmm0
    vaddpd %xmm0, %xmm14, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm12
    vaddsd %xmm13, %xmm12, %xmm12       # xmm12 = rr_new
    # beta = rr_new / rr
    vdivsd %xmm8, %xmm12, %xmm11
    vmovsd %xmm11, 64(%rsp)
    vbroadcastsd 64(%rsp), %ymm11

    # ---------------- p = r + beta*p ----------------
    movq %r13, %rdx
    xorl %ecx, %ecx
.Lbp_v:
    leaq 4(%rcx), %rax
    cmpq %rdx, %rax
    ja .Lbp_t
    vmovupd (%r11,%rcx,8), %ymm0        # r
    vmovupd (%r9,%rcx,8), %ymm1         # p
    vmulpd %ymm11, %ymm1, %ymm1         # beta*p
    vaddpd %ymm0, %ymm1, %ymm1          # + r
    vmovupd %ymm1, (%r9,%rcx,8)         # store p
    addq $4, %rcx
    jmp .Lbp_v
.Lbp_t:
    cmpq %rdx, %rcx
    jae .Lbp_d
    vmovsd (%r11,%rcx,8), %xmm0
    vmovsd (%r9,%rcx,8), %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rcx,8)
    incq %rcx
    jmp .Lbp_t
.Lbp_d:
    vmovapd %xmm12, %xmm8               # rr = rr_new
    decq %rbx
    jnz .Lit

.Lfin:
    vmovapd %xmm8, %xmm0                # return rr
    addq $88, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size cg, .-cg
