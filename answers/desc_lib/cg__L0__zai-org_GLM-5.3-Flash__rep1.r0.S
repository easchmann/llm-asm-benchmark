# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# System V AMD64 ABI, GNU assembler, AT&T syntax.
# Arguments: nx=%rdi  ny=%rsi  nz=%rdx  iters=%rcx  b=%r8  x=%r9  work=8(%rsp)
#
# Stack frame (rsp based, 152 bytes):
#    0: nx            8: ny           16: nz          24: ny*nz
#   32: n            40: iters       48: rr          56: alpha/beta
#   64: (unused)     72: (unused)    80: b           88: x
#   96: work        104: q=work+2n  112: p=work+n
#
# Internal helpers (local, no external calls):
#   apply_impl: rcx=u, r8=v, r9=frame-pointer -> apply stencil
#   dot_impl:   rdi=n, rsi=a, rdx=b -> xmm0 = sum a[i]*b[i]

    .text
    .globl cg
    .type  cg, @function
    .align 16
cg:
    sub  $152, %rsp

# ---- save arguments -------------------------------------------------------
    mov  %rdi, 0(%rsp)          # nx
    mov  %rsi, 8(%rsp)          # ny
    mov  %rdx, 16(%rsp)         # nz
    mov  %rcx, 40(%rsp)         # iters
    mov  %r8, 80(%rsp)          # b
    mov  %r9, 88(%rsp)          # x
    mov  160(%rsp), %rax        # work (7th arg on stack)
    mov  %rax, 96(%rsp)

# ---- strides and sizes ----------------------------------------------------
    mov  8(%rsp), %rax
    imul 16(%rsp), %rax         # ny*nz
    mov  %rax, 24(%rsp)
    mov  0(%rsp), %rcx
    imul %rcx, %rax             # n = nx*ny*nz
    mov  %rax, 32(%rsp)

    mov  96(%rsp), %rcx         # work
    lea  (%rcx,%rax,8), %rdx    # p = work + n
    mov  %rdx, 112(%rsp)
    lea  (%rdx,%rax,8), %rsi    # q = work + 2n
    mov  %rsi, 104(%rsp)

# ---- apply(nx,ny,nz, x, q) : q = A*x --------------------------------------
    mov  88(%rsp), %rcx         # u = x
    mov  104(%rsp), %r8         # v = q
    mov  %rsp, %r9              # frame pointer for helper
    call apply_impl

# ---- r = b - q ; p = r ----------------------------------------------------
    mov  96(%rsp), %rcx         # r
    mov  112(%rsp), %rdx        # p
    mov  104(%rsp), %rsi        # q
    mov  80(%rsp), %rdi         # b
    xor  %r8d, %r8d             # i = 0
.Linit:
    movsd (%rdi,%r8,8), %xmm0   # b[i]
    subsd (%rsi,%r8,8), %xmm0   # - q[i]
    movsd %xmm0, (%rcx,%r8,8)   # r[i]
    movsd %xmm0, (%rdx,%r8,8)   # p[i]
    inc  %r8
    cmp  32(%rsp), %r8
    jl   .Linit

# ---- rr = dot(r, r) -------------------------------------------------------
    mov  32(%rsp), %rdi         # n
    mov  96(%rsp), %rsi         # r
    mov  %rsi, %rdx
    call dot_impl
    movsd %xmm0, 48(%rsp)       # rr

# ---- CG iteration loop ----------------------------------------------------
.Liter:
    mov  40(%rsp), %rax
    test %rax, %rax
    je   .Ldone
    dec  %rax
    mov  %rax, 40(%rsp)

    # apply(p, q)
    mov  112(%rsp), %rcx        # u = p
    mov  104(%rsp), %r8         # v = q
    mov  %rsp, %r9
    call apply_impl

    # alpha = rr / dot(p, q)
    mov  32(%rsp), %rdi
    mov  112(%rsp), %rsi        # p
    mov  104(%rsp), %rdx        # q
    call dot_impl
    movsd 48(%rsp), %xmm1       # rr
    vdivsd %xmm0, %xmm1, %xmm0  # alpha = rr / p.q
    movsd %xmm0, 56(%rsp)

    # x[i] += alpha*p[i] ; r[i] -= alpha*q[i]
    mov  88(%rsp), %rdi         # x
    mov  96(%rsp), %rcx         # r
    mov  112(%rsp), %rdx        # p
    mov  104(%rsp), %rsi        # q
    xor  %r8d, %r8d
.Lupd:
    movsd 56(%rsp), %xmm1       # alpha
    mulsd (%rdx,%r8,8), %xmm1   # alpha*p[i]
    movsd 56(%rsp), %xmm0       # alpha
    mulsd (%rsi,%r8,8), %xmm0   # alpha*q[i]
    movsd (%rdi,%r8,8), %xmm2   # x[i]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi,%r8,8)
    movsd (%rcx,%r8,8), %xmm2   # r[i]
    subsd %xmm0, %xmm2
    movsd %xmm2, (%rcx,%r8,8)
    inc  %r8
    cmp  32(%rsp), %r8
    jl   .Lupd

    # rr_new = dot(r, r)
    mov  32(%rsp), %rdi
    mov  96(%rsp), %rsi
    mov  %rsi, %rdx
    call dot_impl               # xmm0 = rr_new

    # beta = rr_new / rr ; rr = rr_new
    movsd 48(%rsp), %xmm1       # old rr
    vdivsd %xmm1, %xmm0, %xmm0  # beta = rr_new / rr
    movsd %xmm0, 48(%rsp)       # rr = rr_new
    movsd %xmm0, 56(%rsp)       # beta

    # p[i] = r[i] + beta*p[i]
    mov  96(%rsp), %rdx         # r
    mov  112(%rsp), %rcx        # p
    xor  %r8d, %r8d
.Lpupd:
    movsd (%rdx,%r8,8), %xmm0   # r[i]
    movsd (%rcx,%r8,8), %xmm1   # p[i]
    mulsd 56(%rsp), %xmm1       # beta*p[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%r8,8)
    inc  %r8
    cmp  32(%rsp), %r8
    jl   .Lpupd

    jmp  .Liter

.Ldone:
    movsd 48(%rsp), %xmm0       # return rr
    add  $152, %rsp
    ret
    .size cg, .-cg

# ---------------------------------------------------------------------------
# apply_impl: stencil apply.  rcx = u, r8 = v, r9 = cg frame pointer.
# Frame slots used: 0(nx) 8(ny) 16(nz) 24(ny*nz).
# The flattened index c = (i*ny + j)*nz + k advances by 1 per visited point,
# so u/v cursors simply walk forward.  Clobbers only caller-saved registers.
# ---------------------------------------------------------------------------
    .align 16
apply_impl:
    mov  %rcx, %r10             # u cursor
    mov  %r8, %r11              # v cursor
    movsd .LC6(%rip), %xmm1     # 6.0
    xor  %esi, %esi             # ii = 0
.La_i:
    xor  %edi, %edi             # jj = 0
.La_j:
    xor  %ecx, %ecx             # kk = 0
.La_k:
    # s = 6.0 * u[c]
    movsd (%r10), %xmm0
    mulsd %xmm1, %xmm0
    # k-1 neighbour
    test %rcx, %rcx
    je   .Lsk1
    movsd -8(%r10), %xmm2
    subsd %xmm2, %xmm0
.Lsk1:
    # k+1 neighbour (if kk < nz-1)
    mov  16(%r9), %rax
    lea  -1(%rax), %rdx
    cmp  %rdx, %rcx
    jge  .Lsk2
    movsd 8(%r10), %xmm2
    subsd %xmm2, %xmm0
.Lsk2:
    # j-1 neighbour (u[c - nz])
    test %rdi, %rdi
    je   .Lsk3
    mov  16(%r9), %rax          # nz
    neg  %rax
    movsd (%r10,%rax,8), %xmm2
    subsd %xmm2, %xmm0
.Lsk3:
    # j+1 neighbour (if jj < ny-1), u[c + nz]
    mov  8(%r9), %rax           # ny
    lea  -1(%rax), %rdx
    cmp  %rdx, %rdi
    jge  .Lsk4
    mov  16(%r9), %rax
    movsd (%r10,%rax,8), %xmm2
    subsd %xmm2, %xmm0
.Lsk4:
    # i-1 neighbour (u[c - ny*nz])
    test %rsi, %rsi
    je   .Lsk5
    mov  24(%r9), %rax          # ny*nz
    neg  %rax
    movsd (%r10,%rax,8), %xmm2
    subsd %xmm2, %xmm0
.Lsk5:
    # i+1 neighbour (if ii < nx-1), u[c + ny*nz]
    mov  0(%r9), %rax           # nx
    lea  -1(%rax), %rdx
    cmp  %rdx, %rsi
    jge  .Lsk6
    mov  24(%r9), %rax
    movsd (%r10,%rax,8), %xmm2
    subsd %xmm2, %xmm0
.Lsk6:
    movsd %xmm0, (%r11)         # v[c] = s
    add  $8, %r10
    add  $8, %r11
    inc  %rcx
    cmp  16(%r9), %rcx
    jl   .La_k
    inc  %rdi
    cmp  8(%r9), %rdi
    jl   .La_j
    inc  %rsi
    cmp  0(%r9), %rsi
    jl   .La_i
    ret

# ---------------------------------------------------------------------------
# dot_impl: rdi = n, rsi = a, rdx = b -> xmm0 = sum a[i]*b[i].
# AVX (4-wide) main body with scalar tail.  Clobbers only caller-saved regs.
# ---------------------------------------------------------------------------
    .align 16
dot_impl:
    xor  %r9d, %r9d             # i = 0
    vxorpd %xmm0, %xmm0, %xmm0  # vector accumulator (low 128 + upper zeroed)
    mov  %rdi, %rax
    and  $-4, %rax              # 4*floor(n/4)
    test %rax, %rax
    je   .Ld_tail
.Ld_vec:
    vmovupd (%rsi,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add  $4, %r9
    cmp  %rax, %r9
    jl   .Ld_vec
    # horizontal reduce of the 4 partial sums
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ld_tail:
    vxorpd %xmm2, %xmm2, %xmm2  # scalar tail accumulator
.Ld_tl:
    cmp  %rdi, %r9
    jge  .Ld_fin
    movsd (%rsi,%r9,8), %xmm3
    mulsd (%rdx,%r9,8), %xmm3
    addsd %xmm3, %xmm2
    inc  %r9
    jmp  .Ld_tl
.Ld_fin:
    vzeroupper
    vaddsd %xmm2, %xmm0, %xmm0  # vector total + tail total
    ret

    .section .rodata
    .align 8
.LC6:
    .double 6.0
