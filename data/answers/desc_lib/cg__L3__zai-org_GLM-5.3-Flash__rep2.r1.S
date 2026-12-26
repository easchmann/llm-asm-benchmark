# 3D 7-point Laplacian, unpreconditioned conjugate gradient.
#
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# work is split into three length-n buffers inside cg:
#   r  = work + 0    (residual)
#   p  = work + n    (search direction)
#   Ap = work + 2n   (A*p)
#
# Locals relative to %rsp inside cg:
#    0(%rsp)  n     = nx*ny*nz
#    8(%rsp)  ps    = ny*nz
#   16(%rsp)  nx
#   24(%rsp)  ny
#   32(%rsp)  nz
#   40(%rsp)  iters
#   48(%rsp)  rr (current r.r)
#   56(%rsp)  ap_of: i counter
#   64(%rsp)  ap_of: j counter
#   72(%rsp)  ap_of: running q-row pointer
#   80(%rsp)  ap_of: running ap-row pointer
#
# IMPORTANT: ap_of is entered by `call`, so its %rsp is 8 bytes BELOW
# cg's %rsp. All cg-frame slots are therefore accessed at (slot + 8)
# inside ap_of.

    .text
    .globl  cg
    .type   cg, @function

cg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $104, %rsp

    mov     %rdi, 16(%rsp)          # nx
    mov     %rsi, 24(%rsp)          # ny
    mov     %rdx, 32(%rsp)          # nz
    mov     %rcx, 40(%rsp)          # iters
    mov     %r8,  %r14              # b
    mov     %r9,  %r15              # x
    mov     144(%rsp), %r13         # work (arg 7) -> r buffer

    mov     %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, 8(%rsp)           # ps = ny*nz
    mov     %rdi, %rax
    imul    %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, 0(%rsp)           # n  = nx*ny*nz

    lea     (%r13,%rax,8), %rbx     # p  = work + n
    lea     (%rbx,%rax,8), %r12     # Ap = work + 2n

    movabs  $0x4018000000000000, %rax   # 6.0
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm15         # ymm15 = {6,6,6,6} for the stencil

    # ---- r = b - A*x -------------------------------------------------
    mov     %r15, %rdi
    mov     %r12, %rsi
    call    ap_of                   # Ap = A*x
    mov     %r14, %rdi
    mov     %r13, %rsi
    mov     0(%rsp), %rdx
    call    Lcopy                   # r = b
    mov     %r13, %rdi
    mov     %r12, %rsi
    mov     0(%rsp), %rdx
    movabs  $0xBFF0000000000000, %rax   # -1.0
    vmovq   %rax, %xmm0
    call    LK1                     # r -= Ap

    # ---- p = r ; rr = r.r ---------------------------------------------
    mov     %r13, %rdi
    mov     %rbx, %rsi
    mov     0(%rsp), %rdx
    call    Lcopy                   # p = r
    mov     %r13, %rdi
    mov     %r13, %rsi
    mov     0(%rsp), %rdx
    call    Ldot                    # xmm0 = r.r
    vmovsd  %xmm0, 48(%rsp)

    cmpq    $0, 40(%rsp)
    je      .Ldone

.Liter:
    # ---- Ap = A*p ------------------------------------------------------
    mov     %rbx, %rdi
    mov     %r12, %rsi
    call    ap_of

    # ---- alpha = rr / (p.Ap) -------------------------------------------
    mov     %rbx, %rdi
    mov     %r12, %rsi
    mov     0(%rsp), %rdx
    call    Ldot                    # xmm0 = p.Ap
    vmovsd  48(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm0     # xmm0 = rr / pAp  (alpha)

    # ---- x += alpha*p ---------------------------------------------------
    mov     %r15, %rdi
    mov     %rbx, %rsi
    mov     0(%rsp), %rdx
    call    LK1

    # ---- r -= alpha*Ap ---------------------------------------------------
    mov     %r13, %rdi
    mov     %r12, %rsi
    mov     0(%rsp), %rdx
    vxorps  %xmm1, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm1, %xmm0     # xmm0 = -alpha
    call    LK1

    # ---- beta = newrr / rr ; rr = newrr -----------------------------------
    mov     %r13, %rdi
    mov     %r13, %rsi
    mov     0(%rsp), %rdx
    call    Ldot                    # xmm0 = new r.r
    vdivsd  48(%rsp), %xmm0, %xmm0  # beta = newrr / old rr
    vmovsd  %xmm0, 48(%rsp)

    # ---- p = r + beta*p ----------------------------------------------------
    mov     %rbx, %rdi
    mov     %r13, %rsi
    mov     0(%rsp), %rdx
    call    LK2

    decq    40(%rsp)
    jnz     .Liter

.Ldone:
    vmovsd  48(%rsp), %xmm0         # return final r.r
    vzeroupper
    add     $104, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ---------------------------------------------------------------------------
# Lcopy: rdi = src, rsi = dst, rdx = count   -> dst = src
# clobbers rdi, rsi, rdx, ymm0
# ---------------------------------------------------------------------------
Lcopy:
.Lcpl:
    cmp     $4, %rdx
    jb      .Lcpt
    vmovupd (%rdi), %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Lcpl
.Lcpt:
    test    %rdx, %rdx
    je      .Lcpe
    vmovsd  (%rdi), %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jmp     .Lcpt
.Lcpe:
    ret

# ---------------------------------------------------------------------------
# Lsub: rdi = dst, rsi = src, rdx = count   -> dst -= src
# element-wise; preserves %rdi and %rsi (restores them before returning)
# clobbers rdx, ymm0 only
# ---------------------------------------------------------------------------
Lsub:
    push    %rdi
    push    %rsi
.Lsubl:
    cmp     $4, %rdx
    jb      .Lsubt
    vmovupd (%rdi), %ymm0
    vsubpd  (%rsi), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Lsubl
.Lsubt:
    test    %rdx, %rdx
    je      .Lsube
    vmovsd  (%rdi), %xmm0
    vsubsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jmp     .Lsubt
.Lsube:
    pop     %rsi
    pop     %rdi
    ret

# ---------------------------------------------------------------------------
# Ldot: rdi = a, rsi = b, rdx = count  -> xmm0 = sum a[i]*b[i]
# clobbers rdi, rsi, rdx, ymm0-ymm3
# ---------------------------------------------------------------------------
Ldot:
    vxorps  %ymm0, %ymm0, %ymm0
.Ldl:
    cmp     $4, %rdx
    jb      .Ldt
    vmovupd (%rdi), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Ldl
.Ldt:
    test    %rdx, %rdx
    je      .Lde
    vmovsd  (%rdi), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jmp     .Ldt
.Lde:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # low 64 bits = total sum
    ret

# ---------------------------------------------------------------------------
# LK1: rdi = dst, rsi = src, rdx = count, xmm0 = s
#      -> dst[i] += s * src[i]      (dst != src)
# clobbers rdi, rsi, rdx, ymm0-ymm3
# ---------------------------------------------------------------------------
LK1:
    vbroadcastsd %xmm0, %ymm2
.Lk1l:
    cmp     $4, %rdx
    jb      .Lk1t
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Lk1l
.Lk1t:
    test    %rdx, %rdx
    je      .Lk1e
    vmovsd  (%rdi), %xmm0
    vmulsd  (%rsi), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jmp     .Lk1t
.Lk1e:
    ret

# ---------------------------------------------------------------------------
# LK2: rdi = dst, rsi = src, rdx = count, xmm0 = s
#      -> dst[i] = s * dst[i] + src[i]     (used for p = beta*p + r)
# clobbers rdi, rsi, rdx, ymm0-ymm3
# ---------------------------------------------------------------------------
LK2:
    vbroadcastsd %xmm0, %ymm2
.Lk2l:
    cmp     $4, %rdx
    jb      .Lk2t
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm2, %ymm0, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Lk2l
.Lk2t:
    test    %rdx, %rdx
    je      .Lk2e
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm3
    vaddsd  (%rsi), %xmm3, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jmp     .Lk2t
.Lk2e:
    ret

# ---------------------------------------------------------------------------
# ap_of: rdi = q (input array), rsi = ap (output array)
#        -> ap = A*q on the nx x ny x nz grid, where
#           A u(i,j,k) = 6u(i,j,k) - u at the 6 existing neighbours.
#
# Built as: ap = 6*q, then subtract the six neighbour arrays:
#   i-direction: whole contiguous planes (i*ps elements each)
#   j-direction: contiguous rows of nz elements
#   k-direction: row shifted by one element
#
# NOTE: ap_of's %rsp is cg's %rsp minus 8 (return address), so every
# cg-frame slot S is accessed here at S+8(%rsp):
#   n=8, ps=16, nx=24, ny=32, nz=40,
#   i-counter=64, j-counter=72, q-ptr=80, ap-ptr=88
# clobbers rax, rcx, rdx, rdi, rsi, r8-r11, rbp, ymm0; preserves rbx, r12-r15.
# ---------------------------------------------------------------------------
ap_of:
    # ---- ap[i] = 6*q[i] for all n elements --------------------------
    mov     8(%rsp), %rdx           # n
.Lap6:
    cmp     $4, %rdx
    jb      .Lap6t
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rdx
    jmp     .Lap6
.Lap6t:
    test    %rdx, %rdx
    je      .Lap6d
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rdi
    add     $8, %rsi
    dec     %rdx
    jmp     .Lap6t
.Lap6d:
    # restore q/ap base pointers (phase 1 advanced them by exactly 8*n bytes)
    mov     8(%rsp), %rax
    shl     $3, %rax
    sub     %rax, %rdi
    sub     %rax, %rsi
    mov     %rdi, %r10              # q base
    mov     %rsi, %r11              # ap base
    mov     40(%rsp), %rcx          # nz (elements)
    mov     %rcx, %rbp
    shl     $3, %rbp                # rbp = nz*8 (row byte stride)

    # ---- Ap plane i -= Q plane (i-1), i = 1 .. nx-1 -----------------
    mov     24(%rsp), %r8           # nx
    dec     %r8
    jz      .Lipb
    mov     16(%rsp), %rax          # ps
    shl     $3, %rax                # ps*8 bytes
    lea     (%r11,%rax), %rdi       # dst = ap + psb  (plane i=1)
    mov     %r10, %rsi              # src = q         (plane i-1=0)
.Lipa:
    mov     16(%rsp), %rdx          # len = ps
    call    Lsub
    add     %rax, %rdi
    add     %rax, %rsi
    dec     %r8
    jnz     .Lipa
.Lipb:
    # ---- Ap plane i -= Q plane (i+1), i = 0 .. nx-2 -----------------
    mov     24(%rsp), %r8           # nx
    dec     %r8
    jz      .Lij3
    mov     16(%rsp), %rax
    shl     $3, %rax
    mov     %r11, %rdi              # dst = ap        (plane i=0)
    mov     %r10, %rsi
    add     %rax, %rsi              # src = q + psb   (plane i+1=1)
.Lipc:
    mov     16(%rsp), %rdx
    call    Lsub
    add     %rax, %rdi
    add     %rax, %rsi
    dec     %r8
    jnz     .Lipc
.Lij3:
    # ---- per plane i: j-direction rows and k-direction shifts --------
    xor     %r9d, %r9d              # r9 = i*ps (elements)
    mov     24(%rsp), %rax          # nx
    mov     %rax, 64(%rsp)          # i counter (cg slot 56)
.Li3:
    cmpq    $0, 64(%rsp)
    je      .Lapofend

    # Ap row j -= Q row (j-1), j = 1 .. ny-1
    cmpq    $1, 32(%rsp)
    jbe     .Ljpb
    lea     (%r11,%r9,8), %rdi      # ap row j=0
    add     %rbp, %rdi              #        row j=1
    lea     (%r10,%r9,8), %rsi      # q  row j=0
    mov     32(%rsp), %rax          # ny
    dec     %rax
    mov     %rax, 72(%rsp)          # j counter (cg slot 64)
.Ljpa:
    mov     %rcx, %rdx              # len = nz
    call    Lsub
    add     %rbp, %rdi
    add     %rbp, %rsi
    decq    72(%rsp)
    jnz     .Ljpa
.Ljpb:
    # Ap row j -= Q row (j+1), j = 0 .. ny-2
    cmpq    $1, 32(%rsp)
    jbe     .Lkpp
    lea     (%r11,%r9,8), %rdi      # ap row j=0
    lea     (%r10,%r9,8), %rsi      # q  row j=0
    add     %rbp, %rsi              #        row j=1
    mov     32(%rsp), %rax
    dec     %rax
    mov     %rax, 72(%rsp)
.Ljpc:
    mov     %rcx, %rdx
    call    Lsub
    add     %rbp, %rdi
    add     %rbp, %rsi
    decq    72(%rsp)
    jnz     .Ljpc
.Lkpp:
    # k-direction: only if nz > 1
    cmpq    $1, 40(%rsp)
    jbe     .Lnexti
    mov     32(%rsp), %rax          # ny
    mov     %rax, 72(%rsp)          # j counter (cg slot 64)
    lea     (%r10,%r9,8), %rax
    mov     %rax, 80(%rsp)          # q  row pointer (cg slot 72)
    lea     (%r11,%r9,8), %rax
    mov     %rax, 88(%rsp)          # ap row pointer (cg slot 80)
.Lkpl:
    # Ap row[k] -= Q row[k-1]  for k = 1 .. nz-1
    mov     88(%rsp), %rdi
    add     $8, %rdi
    mov     80(%rsp), %rsi
    lea     -1(%rcx), %rdx          # len = nz-1
    call    Lsub
    # Ap row[k] -= Q row[k+1]  for k = 0 .. nz-2
    mov     88(%rsp), %rdi
    mov     80(%rsp), %rsi
    add     $8, %rsi
    lea     -1(%rcx), %rdx
    call    Lsub
    mov     80(%rsp), %rax
    add     %rbp, %rax
    mov     %rax, 80(%rsp)
    mov     88(%rsp), %rax
    add     %rbp, %rax
    mov     %rax, 88(%rsp)
    decq    72(%rsp)
    jnz     .Lkpl
.Lnexti:
    add     16(%rsp), %r9           # r9 += ps
    decq    64(%rsp)
    jnz     .Li3
.Lapofend:
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
