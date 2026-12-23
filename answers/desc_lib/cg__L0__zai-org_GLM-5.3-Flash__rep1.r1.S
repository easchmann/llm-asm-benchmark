# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# System V AMD64, GNU as, AT&T syntax.
# Args: nx=%rdi  ny=%rsi  nz=%rdx  iters=%rcx  b=%r8  x=%r9  work=7th (stack)
#
# cg frame (rsp-relative, 72 bytes after 6 pushes):
#    0(%rsp): b          8(%rsp): x        16(%rsp): work
#   24(%rsp): p=work+n  32(%rsp): q=work+2n
#   40(%rsp): r(=work)  48(%rsp): rr      56(%rsp): alpha/beta
#   64(%rsp): iters remaining
#
# Callee-saved regs in cg:
#   r12 = nx   r13 = ny   r14 = nz   r15 = ny*nz   rbp = n
#
# Internal helpers (local symbols, preserve callee-saved regs):
#   st_apply: rdi=u rsi=v rdx=nx rcx=ny r8=nz -> v = stencil(u)
#   st_dot:   rdi=n rsi=a rdx=b              -> xmm0 = sum(a[i]*b[i])

    .text
    .globl  cg
    .type   cg, @function
    .align  16
cg:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $72, %rsp

    mov   %rdi, %r12                 # nx
    mov   %rsi, %r13                 # ny
    mov   %rdx, %r14                 # nz
    mov   %rcx, 64(%rsp)             # iters remaining (save before rcx reuse)

    mov   %r13, %r15
    imul  %r14, %r15                 # ny*nz
    mov   %r15, %rbp
    imul  %r12, %rbp                 # n = nx*ny*nz

    mov   %r8, 0(%rsp)               # b
    mov   %r9, 8(%rsp)               # x
    mov   128(%rsp), %r8             # work (7th argument, at entry_rsp+8)
    mov   %r8, 16(%rsp)              # save work
    lea   (%r8,%rbp,8), %rax
    mov   %rax, 24(%rsp)             # p = work + n
    lea   (%rax,%rbp,8), %rcx
    mov   %rcx, 32(%rsp)             # q = work + 2n
    mov   %r8, 40(%rsp)              # r = work

    # q = apply(x)
    mov   8(%rsp), %rdi              # u = x
    mov   32(%rsp), %rsi             # v = q
    mov   %r12, %rdx                 # nx
    mov   %r13, %rcx                 # ny
    mov   %r14, %r8                  # nz
    call  st_apply

    # r = b - q ; p = r
    mov   0(%rsp), %rdi              # b
    mov   40(%rsp), %rsi             # r
    mov   32(%rsp), %rdx             # q
    mov   24(%rsp), %rcx             # p
    xor   %eax, %eax
.Linit:
    movsd (%rdi,%rax,8), %xmm0       # b[i]
    subsd (%rdx,%rax,8), %xmm0       # - q[i]
    movsd %xmm0, (%rsi,%rax,8)       # r[i]
    movsd %xmm0, (%rcx,%rax,8)       # p[i]
    inc   %rax
    cmp   %rbp, %rax
    jl    .Linit

    # rr = dot(r, r)
    mov   %rbp, %rdi
    mov   40(%rsp), %rsi
    mov   %rsi, %rdx
    call  st_dot
    movsd %xmm0, 48(%rsp)            # rr

.Liter:
    mov   64(%rsp), %rax
    test  %rax, %rax
    je    .Ldone
    dec   %rax
    mov   %rax, 64(%rsp)

    # q = apply(p)
    mov   24(%rsp), %rdi             # u = p
    mov   32(%rsp), %rsi             # v = q
    mov   %r12, %rdx                 # nx
    mov   %r13, %rcx                 # ny
    mov   %r14, %r8                  # nz
    call  st_apply

    # alpha = rr / dot(p, q)
    mov   %rbp, %rdi
    mov   24(%rsp), %rsi             # p
    mov   32(%rsp), %rdx             # q
    call  st_dot
    movsd 48(%rsp), %xmm1            # rr
    divsd %xmm0, %xmm1               # alpha = rr / p.q
    movsd %xmm1, 56(%rsp)

    # x[i] += alpha*p[i] ; r[i] -= alpha*q[i]
    mov   8(%rsp), %rdi              # x
    mov   40(%rsp), %rsi             # r
    mov   24(%rsp), %rdx             # p
    mov   32(%rsp), %rcx             # q
    xor   %r8d, %r8d
.Lupd:
    movsd (%rdx,%r8,8), %xmm2        # p[i]
    mulsd 56(%rsp), %xmm2            # alpha * p[i]
    movsd (%rdi,%r8,8), %xmm3        # x[i]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdi,%r8,8)

    movsd (%rcx,%r8,8), %xmm2        # q[i]
    mulsd 56(%rsp), %xmm2            # alpha * q[i]
    movsd (%rsi,%r8,8), %xmm3        # r[i]
    subsd %xmm2, %xmm3
    movsd %xmm3, (%rsi,%r8,8)
    inc   %r8
    cmp   %rbp, %r8
    jl    .Lupd

    # rr_new = dot(r, r)
    mov   %rbp, %rdi
    mov   40(%rsp), %rsi
    mov   %rsi, %rdx
    call  st_dot

    # rr = rr_new ; beta = rr_new / rr_old
    movsd %xmm0, %xmm1               # rr_new
    movsd 48(%rsp), %xmm2            # old rr
    movsd %xmm0, 48(%rsp)            # rr = rr_new
    divsd %xmm2, %xmm1               # beta = rr_new / old_rr
    movsd %xmm1, 56(%rsp)

    # p[i] = r[i] + beta*p[i]
    mov   40(%rsp), %rdx             # r
    mov   24(%rsp), %rcx             # p
    xor   %r8d, %r8d
.Lpupd:
    movsd (%rcx,%r8,8), %xmm2        # p[i]
    mulsd 56(%rsp), %xmm2            # beta * p[i]
    addsd (%rdx,%r8,8), %xmm2        # + r[i]
    movsd %xmm2, (%rcx,%r8,8)
    inc   %r8
    cmp   %rbp, %r8
    jl    .Lpupd

    jmp   .Liter

.Ldone:
    movsd 48(%rsp), %xmm0            # return rr
    add   $72, %rsp
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret
    .size cg, .-cg

# ---------------------------------------------------------------------------
# st_apply: v[c] = 6*u[c] - i/j/k neighbours, with u/v cursors walking
# forward through memory (c increases by one for every visited point).
#   in: rdi = u, rsi = v, rdx = nx, rcx = ny, r8 = nz
# Floating point operation order matches the reference exactly:
# 6*u, i-1, i+1, j-1, j+1, k-1, k+1.
# ---------------------------------------------------------------------------
    .align 16
st_apply:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15

    mov   %rdx, %r14                 # nx
    mov   %rcx, %r13                 # ny
    mov   %r8,  %r12                 # nz
    mov   %r13, %r9
    imul  %r12, %r9                  # ny*nz
    mov   %rdi, %rbx                 # u cursor (bytes)
    mov   %rsi, %rbp                 # v cursor
    movsd .LC6(%rip), %xmm3          # 6.0
    xor   %edi, %edi                 # ii
.La_i:
    xor   %esi, %esi                 # jj
.La_j:
    xor   %ecx, %ecx                 # kk
.La_k:
    movsd (%rbx), %xmm0
    mulsd %xmm3, %xmm0               # 6.0 * u[c]

    # i-1 neighbour: if ii > 0, u[c - ny*nz]
    test  %rdi, %rdi
    je    .Lno_im
    mov   %r9, %rax
    shl   $3, %rax
    neg   %rax
    movsd (%rbx,%rax,1), %xmm1
    subsd %xmm1, %xmm0
.Lno_im:
    # i+1 neighbour: if ii < nx-1, u[c + ny*nz]
    lea   -1(%r14), %rax
    cmp   %rax, %rdi
    jge   .Lno_ip
    mov   %r9, %rax
    shl   $3, %rax
    movsd (%rbx,%rax,1), %xmm1
    subsd %xmm1, %xmm0
.Lno_ip:
    # j-1 neighbour: if jj > 0, u[c - nz]
    test  %rsi, %rsi
    je    .Lno_jm
    mov   %r12, %rax
    shl   $3, %rax
    neg   %rax
    movsd (%rbx,%rax,1), %xmm1
    subsd %xmm1, %xmm0
.Lno_jm:
    # j+1 neighbour: if jj < ny-1, u[c + nz]
    lea   -1(%r13), %rax
    cmp   %rax, %rsi
    jge   .Lno_jp
    mov   %r12, %rax
    shl   $3, %rax
    movsd (%rbx,%rax,1), %xmm1
    subsd %xmm1, %xmm0
.Lno_jp:
    # k-1 neighbour: if kk > 0
    test  %rcx, %rcx
    je    .Lno_km
    movsd -8(%rbx), %xmm1
    subsd %xmm1, %xmm0
.Lno_km:
    # k+1 neighbour: if kk < nz-1
    lea   -1(%r12), %rax
    cmp   %rax, %rcx
    jge   .Lno_kp
    movsd 8(%rbx), %xmm1
    subsd %xmm1, %xmm0
.Lno_kp:
    movsd %xmm0, (%rbp)              # v[c]
    add   $8, %rbx
    add   $8, %rbp
    inc   %rcx
    cmp   %r12, %rcx
    jl    .La_k
    inc   %rsi
    cmp   %r13, %rsi
    jl    .La_j
    inc   %rdi
    cmp   %r14, %rdi
    jl    .La_i

    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret
    .size st_apply, .-st_apply

# ---------------------------------------------------------------------------
# st_dot: rdi = n, rsi = a, rdx = b -> xmm0 = sum(a[i]*b[i])
# Plain scalar accumulation in the same order as the reference.
# ---------------------------------------------------------------------------
    .align 16
st_dot:
    xor   %eax, %eax
    pxor  %xmm0, %xmm0
.Ldot_loop:
    cmp   %rdi, %rax
    jge   .Ldot_end
    movsd (%rsi,%rax,8), %xmm1
    mulsd (%rdx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    inc   %rax
    jmp   .Ldot_loop
.Ldot_end:
    ret
    .size st_dot, .-st_dot

    .section .rodata
    .align 8
.LC6:
    .double 6.0
