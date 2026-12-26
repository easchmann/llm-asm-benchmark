# ---------------------------------------------------------------------------
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
#   (A u)(i,j,k) = 6 u(i,j,k) - u(i,j,k+-1) - u(i,j+-1,k) - u(i+-1,j,k)
# with zero outside the grid.  Point (i,j,k) -> index (i*ny + j)*nz + k.
#
# Scratch layout inside `work' (n = nx*ny*nz doubles):
#   work[0   .. n)    A*p  (used as A*x during startup as well)
#   work[n   .. 2n)   residual r
#   work[2n .. 3n)    search direction p
#
# Requires AVX2.  No external calls; internal helper labels only.
# ---------------------------------------------------------------------------
    .text
    .globl  cg
    .type   cg, @function

# ===========================================================================
# PLANE_I : scalar stencil sweep over the i-face whose index is in %r10
#           (all j, all k).  Globals used read-only:
#           rdi=src base, r13=i-stride, r14=j-stride, rbx=nx, rbp=ny, r12=nz
# ===========================================================================
.macro PLANE_I
    mov    %r10, %r11
    imul   %r13, %r11
    mov    %rdi, %r8
    add    %r11, %r8                # row base = src + i*r13
    xor    %edx, %edx               # j = 0
.LpIa\@:
    cmp    %rbp, %rdx
    jae    .LpIc\@
    mov    %r8, %rax
    xor    %ecx, %ecx               # k = 0
.LpIb\@:
    cmp    %r12, %rcx
    jae    .LpIbe\@
    call   .Lpt
    inc    %rcx
    add    $8, %rax
    jmp    .LpIb\@
.LpIbe\@:
    add    %r14, %r8                # next j row
    inc    %rdx
    jmp    .LpIa\@
.LpIc\@:
.endm

# ===========================================================================
# PLANE_J : scalar stencil sweep over the j-face whose index is in %rdx
# ===========================================================================
.macro PLANE_J
    mov    %rdx, %r11
    imul   %r14, %r11
    mov    %rdi, %r8
    add    %r11, %r8                # row base = src + j*r14
    xor    %r10d, %r10d             # i = 0
.LpJa\@:
    cmp    %rbx, %r10
    jae    .LpJc\@
    mov    %r8, %rax
    xor    %ecx, %ecx
.LpJb\@:
    cmp    %r12, %rcx
    jae    .LpJbe\@
    call   .Lpt
    inc    %rcx
    add    $8, %rax
    jmp    .LpJb\@
.LpJbe\@:
    add    %r13, %r8                # next i row
    inc    %r10d
    jmp    .LpJa\@
.LpJc\@:
.endm

# ===========================================================================
# .Lpt : single point stencil
#   rax = &src[idx], r9 = dstbase - srcbase (bytes),
#   ecx = k, edx = j, r10d = i
#   rbx=nx rbp=ny r12=nz r13=i-stride r14=j-stride  (read only)
#   result: dst[idx] = 6*src[idx] - sum of present neighbours
#   clobbers r11, xmm0, xmm1; preserves everything else
# ===========================================================================
.Lpt:
    vmovsd (%rax), %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    test   %ecx, %ecx                # k-1 neighbour?
    je     1f
    vaddsd -8(%rax), %xmm1, %xmm1
1:  lea    1(%rcx), %r11
    cmp    %r12, %r11                # k+1 < nz ?
    jae    2f
    vaddsd 8(%rax), %xmm1, %xmm1
2:  test   %edx, %edx                # j-1 neighbour?
    je     3f
    mov    %rax, %r11
    sub    %r14, %r11
    vaddsd (%r11), %xmm1, %xmm1
3:  lea    1(%rdx), %r11
    cmp    %rbp, %r11                # j+1 < ny ?
    jae    4f
    vaddsd (%rax,%r14), %xmm1, %xmm1
4:  test   %r10d, %r10d              # i-1 neighbour?
    je     5f
    mov    %rax, %r11
    sub    %r13, %r11
    vaddsd (%r11), %xmm1, %xmm1
5:  lea    1(%r10), %r11             # i+1 neighbour?  (test i+1 < nx!)
    cmp    %rbx, %r11
    jae    6f
    vaddsd (%rax,%r13), %xmm1, %xmm1
6:  vmulsd .Lsix(%rip), %xmm0, %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    lea    (%rax,%r9), %r11
    vmovsd %xmm0, (%r11)
    ret

# ===========================================================================
# .Llap : dst = A*src ;  rdi = src base,  rsi = dst base
#   preserves rdi, rsi; clobbers rax,rcx,rdx,r8-r11, ymm0-6
#   The vector part covers 1<=i<=nx-2, 1<=j<=ny-2 with 4-wide chunks over
#   interior k; faces i=0, i=nx-1, j=0, j=ny-1 and the k edges / tails of
#   interior rows are done by .Lpt.
# ===========================================================================
.Llap:
    mov    %rsi, %r9
    sub    %rdi, %r9                # delta = dst - src
    mov    $1, %r10d
.Lli:
    lea    1(%r10), %r11
    cmp    %rbx, %r11
    jae    .Lplanar
    mov    $1, %edx
.Llj:
    lea    1(%rdx), %rax
    cmp    %rbp, %rax
    jae    .Lli_next
    mov    %r10, %r11               # offset = i*r13 + j*r14
    imul   %r13, %r11
    mov    %rdx, %rax
    imul   %r14, %rax
    add    %rax, %r11
    lea    (%rdi,%r11), %r8         # src row pointer
    mov    %r8, %rax
    xor    %ecx, %ecx
    call   .Lpt                     # k = 0
    mov    $1, %ecx
    lea    8(%r8), %rax
.Lvec:
    cmp    48(%rsp), %rcx           # while (k < nz-4):  full 4-wide chunk
    jge    .Lvtail
    vmovupd (%rax), %ymm0           # c
    vmovupd -8(%rax), %ymm1         # k-1
    vmovupd 8(%rax), %ymm2          # k+1
    vmovupd (%rax,%r14), %ymm3      # j+1
    mov    %rax, %r11
    sub    %r14, %r11
    vmovupd (%r11), %ymm4           # j-1
    vmovupd (%rax,%r13), %ymm5      # i+1
    mov    %rax, %r11
    sub    %r13, %r11
    vmovupd (%r11), %ymm6           # i-1
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm1, %ymm1
    vmulpd .Lsix(%rip), %ymm0, %ymm0
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r9)
    add    $32, %rax
    add    $4, %rcx
    jmp    .Lvec
.Lvtail:
    cmp    %r12, %rcx               # k = k0 .. nz-1, scalar
    jae    .Lrowend
    lea    (%r8,%rcx,8), %rax
    call   .Lpt
    inc    %rcx
    jmp    .Lvtail
.Lrowend:
    inc    %rdx
    jmp    .Llj
.Lli_next:
    inc    %r10d
    jmp    .Lli
.Lplanar:
    xor    %r10d, %r10d
    PLANE_I                          # i = 0
    lea    -1(%rbx), %r10
    PLANE_I                          # i = nx-1
    xor    %edx, %edx
    PLANE_J                          # j = 0
    lea    -1(%rbp), %rdx
    PLANE_J                          # j = ny-1
    ret

# ===========================================================================
# .Ldot : xmm0 = sum a[i]*b[i],  rdi=a, rsi=b, rdx=n
# ===========================================================================
.Ldot:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
.Ld8:
    cmp    $8, %rdx
    jb     .Ld4
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vmovupd 32(%rdi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm4, %ymm1, %ymm1
    add    $64, %rdi
    add    $64, %rsi
    sub    $8, %rdx
    jmp    .Ld8
.Ld4:
    cmp    $4, %rdx
    jb     .Lds
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add    $32, %rdi
    add    $32, %rsi
    sub    $4, %rdx
    jmp    .Ld4
.Lds:
    test   %rdx, %rdx
    je     .Ldr
    vmovsd (%rdi), %xmm2
    vmovsd (%rsi), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add    $8, %rdi
    add    $8, %rsi
    dec    %rdx
    jmp    .Lds
.Ldr:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm2
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm0
    ret

# ===========================================================================
# .Linit : r = b - Ax ;  p = r ;  xmm0 = r.r
#   rdi = Ax, rsi = b, rdx = n, r8 = r dest, r9 = p dest
# ===========================================================================
.Linit:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
.Lni8:
    cmp    $8, %rdx
    jb     .Lni4
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vsubpd %ymm2, %ymm3, %ymm4      # rv = b - Ax
    vmulpd %ymm4, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm4, (%r8)
    vmovupd %ymm4, (%r9)
    vmovupd 32(%rdi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vsubpd %ymm2, %ymm3, %ymm4
    vmulpd %ymm4, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    vmovupd %ymm4, 32(%r8)
    vmovupd %ymm4, 32(%r9)
    add    $64, %rdi
    add    $64, %rsi
    add    $64, %r8
    add    $64, %r9
    sub    $8, %rdx
    jmp    .Lni8
.Lni4:
    cmp    $4, %rdx
    jb     .Lnis
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vsubpd %ymm2, %ymm3, %ymm4
    vmulpd %ymm4, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm4, (%r8)
    vmovupd %ymm4, (%r9)
    add    $32, %rdi
    add    $32, %rsi
    add    $32, %r8
    add    $32, %r9
    sub    $4, %rdx
    jmp    .Lni4
.Lnis:
    vxorpd %xmm2, %xmm2, %xmm2
.Lnil:
    test   %rdx, %rdx
    je     .Lnie
    vmovsd (%rdi), %xmm3
    vmovsd (%rsi), %xmm4
    vsubsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm4, (%r8)
    vmovsd %xmm4, (%r9)
    add    $8, %rdi
    add    $8, %rsi
    add    $8, %r8
    add    $8, %r9
    dec    %rdx
    jmp    .Lnil
.Lnie:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm0, %xmm3, %xmm3
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm1, %xmm4, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm0
    ret

# ===========================================================================
# .Lfupd : x += alpha*p ;  r -= alpha*Ap
#   xmm0 = alpha, rdi = p, rsi = Ap, rdx = x, rcx = r, r8 = n
# ===========================================================================
.Lfupd:
    vbroadcastsd %xmm0, %ymm8
.Lfu8:
    cmp    $4, %r8
    jb     .Lfus
    vmovupd (%rdi), %ymm1
    vmulpd %ymm8, %ymm1, %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    vmovupd (%rsi), %ymm3
    vmulpd %ymm8, %ymm3, %ymm3
    vmovupd (%rcx), %ymm4
    vsubpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    add    $32, %rdi
    add    $32, %rsi
    add    $32, %rdx
    add    $32, %rcx
    sub    $4, %r8
    jmp    .Lfu8
.Lfus:
    test   %r8, %r8
    je     .Lfue
    vmovsd (%rdi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    vmovsd (%rsi), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd (%rcx), %xmm4
    vsubsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)
    add    $8, %rdi
    add    $8, %rsi
    add    $8, %rdx
    add    $8, %rcx
    dec    %r8
    jmp    .Lfus
.Lfue:
    ret

# ===========================================================================
# .Lpupd : p = r + beta*p ;  xmm0 = beta, rdi = r, rsi = p, rdx = n
# ===========================================================================
.Lpupd:
    vbroadcastsd %xmm0, %ymm8
.Lpu8:
    cmp    $4, %rdx
    jb     .Lpus
    vmovupd (%rsi), %ymm1
    vmulpd %ymm8, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add    $32, %rdi
    add    $32, %rsi
    sub    $4, %rdx
    jmp    .Lpu8
.Lpus:
    test   %rdx, %rdx
    je     .Lpue
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %rdx
    jmp    .Lpus
.Lpue:
    ret

# ===========================================================================
# cg
# ===========================================================================
cg:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    sub    $80, %rsp

    # local frame (offsets from rsp; inside .Llap add 8 because of the
    # return address pushed by `call .Llap'):
    #   0: n    8: rr   16: x   24: work   32: iters   40: nz-4   48: b
    mov    %rdi, %rbx               # nx
    mov    %rsi, %rbp               # ny
    mov    %rdx, %r12               # nz
    mov    %rcx, 32(%rsp)           # iters
    mov    %r9, 16(%rsp)            # x
    mov    %r8, 48(%rsp)            # b
    mov    128(%rsp), %rax          # work  (7th argument)
    mov    %rax, 24(%rsp)

    mov    %r12, %r14
    shl    $3, %r14                 # j stride (bytes) = 8*nz
    mov    %rbp, %r13
    imul   %r12, %r13
    shl    $3, %r13                 # i stride (bytes) = 8*ny*nz
    mov    %rbx, %rax
    imul   %rbp, %rax
    imul   %r12, %rax               # n = nx*ny*nz
    mov    %rax, (%rsp)
    mov    %r12, %r11
    sub    $4, %r11
    mov    %r11, 40(%rsp)           # vector-chunk limit = nz-4

    # ---- startup:  Ax -> work[0..n) -----------------------------------
    mov    16(%rsp), %rdi           # src = x
    mov    24(%rsp), %rsi           # dst = work
    call   .Llap

    # ---- r = b - Ax ;  p = r ;  rr = r.r -------------------------------
    mov    24(%rsp), %rdi           # Ax
    mov    48(%rsp), %rsi           # b
    mov    (%rsp), %rax
    lea    (%rdi,%rax,8), %r8       # r = work + n
    lea    (%r8,%rax,8), %r9        # p = work + 2n
    mov    %rax, %rdx
    call   .Linit
    vmovsd %xmm0, 8(%rsp)           # rr

    # ---- CG iterations --------------------------------------------------
    mov    32(%rsp), %rcx
    test   %rcx, %rcx
    je     .Ldone                   # xmm0 = rr
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0           # rr == 0  ->  already converged
    je     .Ldone

.Lloop:
    # Ap = A*p
    mov    24(%rsp), %rsi           # dst = work
    mov    (%rsp), %rax
    lea    (%rsi,%rax,8), %rdi
    lea    (%rdi,%rax,8), %rdi      # src = p = work + 2n
    call   .Llap
    # pAp = p . Ap
    mov    (%rsp), %rdx
    call   .Ldot                    # xmm0 = pAp
    # if pAp == 0, p (== r) is 0 -> fully converged; avoid 0/0 = NaN
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1           # compare 0 with pAp
    jne    1f
    vxorpd %xmm0, %xmm0, %xmm0      # return 0.0
    jmp    .Ldone
1:
    # alpha = rr / pAp
    vmovsd 8(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm3
    # x += alpha*p ;  r -= alpha*Ap
    mov    24(%rsp), %rsi           # Ap = work
    mov    (%rsp), %rax
    mov    %rax, %r8                # n
    lea    (%rsi,%rax,8), %rcx      # r
    lea    (%rsi,%rax,8), %rdi
    lea    (%rdi,%rax,8), %rdi      # p
    mov    16(%rsp), %rdx           # x
    vmovaps %xmm3, %xmm0
    call   .Lfupd
    # rrn = r . r
    mov    24(%rsp), %rdi
    mov    (%rsp), %rax
    lea    (%rdi,%rax,8), %rdi      # r
    mov    %rdi, %rsi
    mov    %rax, %rdx
    call   .Ldot
    # beta = rrn / rr_old ;  rr = rrn
    vmovsd 8(%rsp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm3
    vmovsd %xmm0, 8(%rsp)
    # p = r + beta*p
    mov    24(%rsp), %rsi
    lea    (%rsi,%rax,8), %rdi      # r
    lea    (%rdi,%rax,8), %rsi      # p
    mov    %rax, %rdx
    vmovaps %xmm3, %xmm0
    call   .Lpupd

    decq   32(%rsp)
    jnz    .Lloop
    vmovsd 8(%rsp), %xmm0           # return final r.r

.Ldone:
    vzeroupper
    add    $80, %rsp
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

# ---------------------------------------------------------------------------
    .section .rodata
    .balign 32
.Lsix:
    .double 6.0, 6.0, 6.0, 6.0

    .text
    .size   cg, .-cg
