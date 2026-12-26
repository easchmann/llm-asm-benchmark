# cg - conjugate-gradient solver on an nx x ny x nz grid
# GNU assembler, AT&T syntax, x86-64 System V, scalar SSE2 only.

    .section .rodata
    .p2align 3
.Lconst_six:
    .double 6.0

    .text
    .p2align 4
    .globl cg
    .type  cg, @function

# ---------------------------------------------------------------------------
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#   rdi=nx  rsi=ny  rdx=nz  rcx=iters  r8=b  r9=x  [rsp+8]=work
# ---------------------------------------------------------------------------
cg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $64, %rsp

    movq  %rdi, 0(%rsp)          # nx
    movq  %rsi, 8(%rsp)          # ny
    movq  %rdx, 16(%rsp)         # nz
    movq  %rcx, 24(%rsp)         # iters
    movq  %r8,  32(%rsp)         # b
    movq  %r9,  40(%rsp)         # x
    # 48(%rsp) : iteration counter (survives helper calls)
    # work (7th argument) is at 120(%rsp) : 8(ret) + 48(pushes) + 64(local)

    # n = nx*ny*nz
    movq  %rdi, %r12
    imulq %rsi, %r12
    imulq %rdx, %r12

    # r = work,  p = work + n,  q = work + 2n   (element pointers)
    movq  120(%rsp), %r11
    movq  %r11, %r13                       # r
    leaq  (%r11,%r12,8), %r14              # p
    leaq  (%r14,%r12,8), %r15              # q

    movq  32(%rsp), %rbx                   # b  (persistent)
    movq  40(%rsp), %rbp                   # x  (persistent)

    # ---------------- apply(nx,ny,nz, x, q) ----------------
    movq  0(%rsp), %rdi
    movq  8(%rsp), %rsi
    movq  16(%rsp), %rdx
    movq  %rbp, %r8
    movq  %r15, %r9
    call  .Lapply

    # ---------------- r = b - q ;  p = r ----------------
    xorl  %eax, %eax
.Lcg_init:
    movsd (%rbx,%rax,8), %xmm0
    subsd (%r15,%rax,8), %xmm0
    movsd %xmm0, (%r13,%rax,8)
    movsd %xmm0, (%r14,%rax,8)
    incq  %rax
    cmpq  %r12, %rax
    jb    .Lcg_init

    # ---------------- rr = dot(n, r, r) ----------------
    movq  %r12, %rdi
    movq  %r13, %rsi
    movq  %r13, %rdx
    call  .Ldot
    movsd %xmm0, %xmm8                     # rr (persists in xmm8)

    # ---------------- iteration loop ----------------
    movq  24(%rsp), %rcx                   # iters
    testq %rcx, %rcx
    jz    .Lcg_ret
    movq  %rcx, 48(%rsp)

.Lcg_iter:
    # apply(nx,ny,nz, p, q)
    movq  0(%rsp), %rdi
    movq  8(%rsp), %rsi
    movq  16(%rsp), %rdx
    movq  %r14, %r8
    movq  %r15, %r9
    call  .Lapply

    # pq = dot(n, p, q)
    movq  %r12, %rdi
    movq  %r14, %rsi
    movq  %r15, %rdx
    call  .Ldot
    # alpha = rr / pq                     (persists in xmm9)
    movsd %xmm8, %xmm9
    divsd %xmm0, %xmm9

    # x[i] += alpha * p[i] ;  r[i] -= alpha * q[i]
    xorl  %eax, %eax
.Lcg_xr:
    movsd (%r14,%rax,8), %xmm1
    mulsd %xmm9, %xmm1
    addsd (%rbp,%rax,8), %xmm1
    movsd %xmm1, (%rbp,%rax,8)

    movsd (%r15,%rax,8), %xmm2
    mulsd %xmm9, %xmm2
    movsd (%r13,%rax,8), %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm3, (%r13,%rax,8)
    incq  %rax
    cmpq  %r12, %rax
    jb    .Lcg_xr

    # rr_new = dot(n, r, r)
    movq  %r12, %rdi
    movq  %r13, %rsi
    movq  %r13, %rdx
    call  .Ldot
    # beta = rr_new / rr                  (persists in xmm10); rr = rr_new
    movsd %xmm0, %xmm10
    divsd %xmm8, %xmm10
    movsd %xmm0, %xmm8

    # p[i] = r[i] + beta * p[i]
    xorl  %eax, %eax
.Lcg_p:
    movsd (%r14,%rax,8), %xmm1
    mulsd %xmm10, %xmm1
    addsd (%r13,%rax,8), %xmm1
    movsd %xmm1, (%r14,%rax,8)
    incq  %rax
    cmpq  %r12, %rax
    jb    .Lcg_p

    decq  48(%rsp)
    jnz   .Lcg_iter

.Lcg_ret:
    movsd %xmm8, %xmm0
    addq  $64, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size cg, .-cg

# ---------------------------------------------------------------------------
# Local helper: apply(nx,ny,nz,u,v)
#   rdi=nx  rsi=ny  rdx=nz  r8=u  r9=v     (may clobber caller-saved regs)
#
# Register plan (inside apply):
#   rax = i, rdx = j, rbx = 8k, rcx = byte offset 8*c (c=(i*ny+j)*nz+k)
#   rdi = nx, rsi = ny
#   r8  = u,    r9  = v
#   rbp = u - 8*ny*nz   (i-1 neighbour base)
#   r12 = u + 8*ny*nz   (i+1 neighbour base)
#   r13 = u - 8*nz      (j-1 neighbour base)
#   r14 = u + 8*nz      (j+1 neighbour base)
#   r10 = nx-1, r11 = ny-1, r15 = 8*nz - 8, [rsp] = 8*nz (k-loop limit)
# ---------------------------------------------------------------------------
    .p2align 4
.Lapply:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    movq  %rdx, %r15
    shlq  $3, %r15                         # 8*nz
    movq  %r15, (%rsp)                     # k-loop limit (bytes)
    movq  %r8, %r13
    subq  %r15, %r13                       # u - 8*nz
    movq  %r8, %r14
    addq  %r15, %r14                       # u + 8*nz
    movq  %rsi, %r10
    imulq %rdx, %r10
    shlq  $3, %r10                         # 8*ny*nz
    movq  %r8, %rbp
    subq  %r10, %rbp                       # u - 8*ny*nz
    movq  %r8, %r12
    addq  %r10, %r12                       # u + 8*ny*nz
    leaq  -8(%r15), %r15                   # 8*nz - 8
    movq  %rdi, %r10
    decq  %r10                             # nx - 1
    movq  %rsi, %r11
    decq  %r11                             # ny - 1
    movsd .Lconst_six(%rip), %xmm1         # 6.0

    xorl  %eax, %eax                       # i = 0
    xorl  %ecx, %ecx                       # 8*c = 0
.Lap_i:
    xorl  %edx, %edx                       # j = 0
.Lap_j:
    xorl  %ebx, %ebx                       # 8*k = 0
    # rcx holds 8*c for the first k of this (i,j)
.Lap_k:
    movsd (%r8,%rcx), %xmm0
    mulsd %xmm1, %xmm0                     # 6*u[c]

    testq %rax, %rax                       # i > 0 ?
    jz    .Lap_ni0
    subsd (%rbp,%rcx), %xmm0               # - u[c-ny*nz]
.Lap_ni0:
    cmpq  %r10, %rax                       # i == nx-1 ?
    je    .Lap_ni1
    subsd (%r12,%rcx), %xmm0               # - u[c+ny*nz]
.Lap_ni1:
    testq %rdx, %rdx                       # j > 0 ?
    jz    .Lap_nj0
    subsd (%r13,%rcx), %xmm0               # - u[c-nz]
.Lap_nj0:
    cmpq  %r11, %rdx                       # j == ny-1 ?
    je    .Lap_nj1
    subsd (%r14,%rcx), %xmm0               # - u[c+nz]
.Lap_nj1:
    testq %rbx, %rbx                       # k > 0 ?
    jz    .Lap_nk0
    subsd -8(%r8,%rcx), %xmm0              # - u[c-1]
.Lap_nk0:
    cmpq  %r15, %rbx                       # k == nz-1 ?
    je    .Lap_nk1
    subsd 8(%r8,%rcx), %xmm0               # - u[c+1]
.Lap_nk1:
    movsd %xmm0, (%r9,%rcx)                # v[c] = s

    addq  $8, %rbx                         # 8*k += 8
    addq  $8, %rcx                         # 8*c += 8 (k stride)
    cmpq  (%rsp), %rbx
    jb    .Lap_k
    # rcx has now advanced by 8*nz -> base of next j
    incq  %rdx
    cmpq  %rsi, %rdx
    jb    .Lap_j
    # rcx has now advanced by 8*ny*nz -> base of next i
    incq  %rax
    cmpq  %rdi, %rax
    jb    .Lap_i

    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

# ---------------------------------------------------------------------------
# Local helper: dot(n,a,b) -> xmm0
#   rdi=n  rsi=a  rdx=b     (may clobber caller-saved regs)
# ---------------------------------------------------------------------------
    .p2align 4
.Ldot:
    pxor  %xmm0, %xmm0
    movq  %rdi, %rax
    shrq  $2, %rax                         # number of 4-element groups
    andq  $3, %rdi                         # remainder count
    pxor  %xmm1, %xmm1
    pxor  %xmm2, %xmm2
    pxor  %xmm3, %xmm3
    testq %rax, %rax
    jz    .Ldt_tail
.Ldt_quad:
    movsd (%rsi), %xmm4
    mulsd (%rdx), %xmm4
    addsd %xmm4, %xmm0
    movsd 8(%rsi), %xmm5
    mulsd 8(%rdx), %xmm5
    addsd %xmm5, %xmm1
    movsd 16(%rsi), %xmm6
    mulsd 16(%rdx), %xmm6
    addsd %xmm6, %xmm2
    movsd 24(%rsi), %xmm7
    mulsd 24(%rdx), %xmm7
    addsd %xmm7, %xmm3
    addq  $32, %rsi
    addq  $32, %rdx
    decq  %rax
    jnz   .Ldt_quad
    addsd %xmm1, %xmm0
    addsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
.Ldt_tail:
    testq %rdi, %rdi
    jz    .Ldt_done
.Ldt_rest:
    movsd (%rsi), %xmm4
    mulsd (%rdx), %xmm4
    addsd %xmm4, %xmm0
    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rdi
    jnz   .Ldt_rest
.Ldt_done:
    ret

    .section .note.GNU-stack,"",@progbits
