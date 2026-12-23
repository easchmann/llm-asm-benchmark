# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# rdi=nx  rsi=ny  rdx=nz  rcx=iters  r8=b  r9=x  16(%rbp)=work
#
# work layout:  r = work, p = work + n, q = work + 2n   (n = nx*ny*nz)
#
# Frame slots (relative to %rbp):
#   -48 nx      -56 ny      -64 nz      -72 n       -80 si(=ny*nz)
#   -88 iters   -96 b       -104 x      -112 r      -120 p
#  -128 q      -136 rr     -144 alpha  -152 tmp
#  -176 si*8   -184 nz*8   -192 nx-1   -200 ny-1

    .text
    .globl cg
    .type  cg,@function
cg:
    push    %rbp
    mov     %rsp,%rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $224,%rsp

    mov     %rdi,-48(%rbp)          # nx
    mov     %rsi,-56(%rbp)          # ny
    mov     %rdx,-64(%rbp)          # nz
    mov     %rcx,-88(%rbp)          # iters
    mov     %r8,-96(%rbp)           # b
    mov     %r9,-104(%rbp)          # x

    lea     -1(%rdi),%rax
    mov     %rax,-192(%rbp)         # nx-1
    lea     -1(%rsi),%rax
    mov     %rax,-200(%rbp)         # ny-1
    lea     0(,%rdx,8),%rax
    mov     %rax,-184(%rbp)         # nz*8

    mov     %rsi,%rax
    imul    %rdx,%rax               # si = ny*nz
    mov     %rax,-80(%rbp)
    mov     %rax,%r10
    shl     $3,%r10
    mov     %r10,-176(%rbp)         # si*8
    imul    %rdi,%rax               # n = nx*ny*nz
    mov     %rax,-72(%rbp)

    mov     16(%rbp),%rcx           # work
    mov     %rcx,-112(%rbp)         # r
    lea     (%rcx,%rax,8),%rdx
    mov     %rdx,-120(%rbp)         # p
    lea     (%rdx,%rax,8),%rdx
    mov     %rdx,-128(%rbp)         # q

# ---- q = A(x) ----
    mov     -104(%rbp),%rdi
    mov     -128(%rbp),%rsi
    call    .Lstencil

# ---- r = b - q ; p = r ; rr = r.r ----
    mov     -96(%rbp),%rdi
    mov     -128(%rbp),%rsi
    mov     -112(%rbp),%rdx
    mov     -120(%rbp),%rcx
    mov     -72(%rbp),%r8
    call    .Linit
    vmovsd  %xmm0,-136(%rbp)

# ---- iteration loop ----
.Lmain:
    cmpq    $0,-88(%rbp)
    jle     .Ldone

    # q = A(p)
    mov     -120(%rbp),%rdi
    mov     -128(%rbp),%rsi
    call    .Lstencil

    # pq = p.q
    mov     -120(%rbp),%rdi
    mov     -128(%rbp),%rsi
    mov     -72(%rbp),%rdx
    call    .Ldot

    # alpha = rr / pq
    vmovsd  -136(%rbp),%xmm1
    vdivsd  %xmm0,%xmm1,%xmm1
    vmovsd  %xmm1,-144(%rbp)

    # x += alpha*p
    mov     -104(%rbp),%rdi
    mov     -120(%rbp),%rsi
    mov     -72(%rbp),%rdx
    vmovsd  -144(%rbp),%xmm0
    call    .Laxpy

    # r += (-alpha)*q
    mov     -112(%rbp),%rdi
    mov     -128(%rbp),%rsi
    mov     -72(%rbp),%rdx
    vmovsd  -144(%rbp),%xmm0
    vxorpd  .Lneg(%rip),%xmm0,%xmm0
    call    .Laxpy

    # rr_new = r.r
    mov     -112(%rbp),%rdi
    mov     %rdi,%rsi
    mov     -72(%rbp),%rdx
    call    .Ldot
    vmovsd  %xmm0,-152(%rbp)

    # beta = rr_new / rr
    vmovsd  -136(%rbp),%xmm1
    vdivsd  %xmm1,%xmm0,%xmm0

    # p = r + beta*p
    mov     -120(%rbp),%rdi
    mov     -112(%rbp),%rsi
    mov     -72(%rbp),%rdx
    call    .Lxpby

    mov     -152(%rbp),%rax
    mov     %rax,-136(%rbp)
    decq    -88(%rbp)
    jmp     .Lmain

.Ldone:
    vmovsd  -136(%rbp),%xmm0
    vzeroupper
    lea     -40(%rbp),%rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# =====================================================================
# .Lstencil :  out = A(u)
#   rdi = u, rsi = out  (both preserved)
#   clobbers rax,rcx,rdx,rbx,r8-r15, ymm0-ymm8
# =====================================================================
.Lstencil:
    vbroadcastsd .Lsix(%rip),%ymm8
    xor     %rbx,%rbx                   # byte offset of current row
    xor     %r8,%r8                     # i
.Lst_i:
    xor     %r9,%r9                     # j
.Lst_j:
    lea     (%rdi,%rbx),%r10            # u  row base
    lea     (%rsi,%rbx),%r11            # out row base

    mov     -176(%rbp),%rax             # si*8
    # ---- i-1 plane ----
    mov     %r10,%r12
    vpcmpeqd %ymm4,%ymm4,%ymm4
    test    %r8,%r8
    jnz     1f
    vxorpd  %ymm4,%ymm4,%ymm4
    jmp     2f
1:  sub     %rax,%r12
2:
    # ---- i+1 plane ----
    mov     %r10,%r13
    vpcmpeqd %ymm5,%ymm5,%ymm5
    mov     -192(%rbp),%rdx
    cmp     %rdx,%r8
    jl      1f
    vxorpd  %ymm5,%ymm5,%ymm5
    jmp     2f
1:  add     %rax,%r13
2:
    mov     -184(%rbp),%rax             # nz*8
    # ---- j-1 line ----
    mov     %r10,%r14
    vpcmpeqd %ymm6,%ymm6,%ymm6
    test    %r9,%r9
    jnz     1f
    vxorpd  %ymm6,%ymm6,%ymm6
    jmp     2f
1:  sub     %rax,%r14
2:
    # ---- j+1 line ----
    mov     %r10,%r15
    vpcmpeqd %ymm7,%ymm7,%ymm7
    mov     -200(%rbp),%rdx
    cmp     %rdx,%r9
    jl      1f
    vxorpd  %ymm7,%ymm7,%ymm7
    jmp     2f
1:  add     %rax,%r15
2:
    mov     -64(%rbp),%rcx              # nz

# ---- pass 1: out[k] = 6*u[k] - planes (masked) ----
    xor     %rax,%rax
    mov     %rcx,%rdx
    sub     $4,%rdx
    js      .Lst_p1t
.Lst_p1v:
    vmovupd (%r10,%rax,8),%ymm0
    vmulpd  %ymm8,%ymm0,%ymm0
    vmovupd (%r12,%rax,8),%ymm1
    vandpd  %ymm4,%ymm1,%ymm1
    vsubpd  %ymm1,%ymm0,%ymm0
    vmovupd (%r13,%rax,8),%ymm2
    vandpd  %ymm5,%ymm2,%ymm2
    vsubpd  %ymm2,%ymm0,%ymm0
    vmovupd (%r14,%rax,8),%ymm1
    vandpd  %ymm6,%ymm1,%ymm1
    vsubpd  %ymm1,%ymm0,%ymm0
    vmovupd (%r15,%rax,8),%ymm2
    vandpd  %ymm7,%ymm2,%ymm2
    vsubpd  %ymm2,%ymm0,%ymm0
    vmovupd %ymm0,(%r11,%rax,8)
    add     $4,%rax
    cmp     %rax,%rdx
    jge     .Lst_p1v
.Lst_p1t:
    cmp     %rcx,%rax
    jge     .Lst_p1d
.Lst_p1s:
    vmovsd  (%r10,%rax,8),%xmm0
    vmulsd  %xmm8,%xmm0,%xmm0
    vmovsd  (%r12,%rax,8),%xmm1
    vandpd  %xmm4,%xmm1,%xmm1
    vsubsd  %xmm1,%xmm0,%xmm0
    vmovsd  (%r13,%rax,8),%xmm2
    vandpd  %xmm5,%xmm2,%xmm2
    vsubsd  %xmm2,%xmm0,%xmm0
    vmovsd  (%r14,%rax,8),%xmm1
    vandpd  %xmm6,%xmm1,%xmm1
    vsubsd  %xmm1,%xmm0,%xmm0
    vmovsd  (%r15,%rax,8),%xmm2
    vandpd  %xmm7,%xmm2,%xmm2
    vsubsd  %xmm2,%xmm0,%xmm0
    vmovsd  %xmm0,(%r11,%rax,8)
    inc     %rax
    cmp     %rcx,%rax
    jl      .Lst_p1s
.Lst_p1d:

# ---- pass 2: out[k] -= u[k-1]  for k = 1 .. nz-1 ----
    xor     %rax,%rax
    mov     %rcx,%rdx
    sub     $5,%rdx
    js      .Lst_p2t
.Lst_p2v:
    vmovupd (%r10,%rax,8),%ymm0
    vmovupd 8(%r11,%rax,8),%ymm1
    vsubpd  %ymm0,%ymm1,%ymm1
    vmovupd %ymm1,8(%r11,%rax,8)
    add     $4,%rax
    cmp     %rax,%rdx
    jge     .Lst_p2v
.Lst_p2t:
    mov     %rcx,%rdx
    dec     %rdx
    cmp     %rdx,%rax
    jge     .Lst_p2d
.Lst_p2s:
    vmovsd  (%r10,%rax,8),%xmm0
    vmovsd  8(%r11,%rax,8),%xmm1
    vsubsd  %xmm0,%xmm1,%xmm1
    vmovsd  %xmm1,8(%r11,%rax,8)
    inc     %rax
    cmp     %rdx,%rax
    jl      .Lst_p2s
.Lst_p2d:

# ---- pass 3: out[k] -= u[k+1]  for k = 0 .. nz-2 ----
    xor     %rax,%rax
    mov     %rcx,%rdx
    sub     $5,%rdx
    js      .Lst_p3t
.Lst_p3v:
    vmovupd 8(%r10,%rax,8),%ymm0
    vmovupd (%r11,%rax,8),%ymm1
    vsubpd  %ymm0,%ymm1,%ymm1
    vmovupd %ymm1,(%r11,%rax,8)
    add     $4,%rax
    cmp     %rax,%rdx
    jge     .Lst_p3v
.Lst_p3t:
    mov     %rcx,%rdx
    dec     %rdx
    cmp     %rdx,%rax
    jge     .Lst_p3d
.Lst_p3s:
    vmovsd  8(%r10,%rax,8),%xmm0
    vmovsd  (%r11,%rax,8),%xmm1
    vsubsd  %xmm0,%xmm1,%xmm1
    vmovsd  %xmm1,(%r11,%rax,8)
    inc     %rax
    cmp     %rdx,%rax
    jl      .Lst_p3s
.Lst_p3d:

    mov     -184(%rbp),%rax             # nz*8
    add     %rax,%rbx
    inc     %r9
    mov     -56(%rbp),%rdx
    cmp     %rdx,%r9
    jl      .Lst_j
    inc     %r8
    mov     -48(%rbp),%rdx
    cmp     %rdx,%r8
    jl      .Lst_i
    ret

# =====================================================================
# .Linit :  r = b - q ; p = r ; return (r.r) in xmm0
#   rdi = b, rsi = q, rdx = r, rcx = p, r8 = n
# =====================================================================
.Linit:
    vxorpd  %ymm0,%ymm0,%ymm0
    xor     %rax,%rax
    mov     %r8,%r9
    sub     $4,%r9
    js      .Lin_t
.Lin_v:
    vmovupd (%rdi,%rax,8),%ymm1
    vsubpd  (%rsi,%rax,8),%ymm1,%ymm1
    vmovupd %ymm1,(%rdx,%rax,8)
    vmovupd %ymm1,(%rcx,%rax,8)
    vmulpd  %ymm1,%ymm1,%ymm2
    vaddpd  %ymm2,%ymm0,%ymm0
    add     $4,%rax
    cmp     %rax,%r9
    jge     .Lin_v
.Lin_t:
    vextractf128 $1,%ymm0,%xmm1
    vaddpd  %xmm1,%xmm0,%xmm0
    vunpckhpd %xmm0,%xmm0,%xmm1
    vaddsd  %xmm1,%xmm0,%xmm0
    cmp     %r8,%rax
    jge     .Lin_d
.Lin_s:
    vmovsd  (%rdi,%rax,8),%xmm1
    vsubsd  (%rsi,%rax,8),%xmm1,%xmm1
    vmovsd  %xmm1,(%rdx,%rax,8)
    vmovsd  %xmm1,(%rcx,%rax,8)
    vmulsd  %xmm1,%xmm1,%xmm2
    vaddsd  %xmm2,%xmm0,%xmm0
    inc     %rax
    cmp     %r8,%rax
    jl      .Lin_s
.Lin_d:
    ret

# =====================================================================
# .Ldot :  xmm0 = sum a[i]*b[i]
#   rdi = a, rsi = b, rdx = n
# =====================================================================
.Ldot:
    vxorpd  %ymm0,%ymm0,%ymm0
    vxorpd  %ymm2,%ymm2,%ymm2
    xor     %rax,%rax
    mov     %rdx,%rcx
    sub     $8,%rcx
    js      .Ldot_t4
.Ldot_v8:
    vmovupd (%rdi,%rax,8),%ymm1
    vmulpd  (%rsi,%rax,8),%ymm1,%ymm1
    vaddpd  %ymm1,%ymm0,%ymm0
    vmovupd 32(%rdi,%rax,8),%ymm3
    vmulpd  32(%rsi,%rax,8),%ymm3,%ymm3
    vaddpd  %ymm3,%ymm2,%ymm2
    add     $8,%rax
    cmp     %rax,%rcx
    jge     .Ldot_v8
.Ldot_t4:
    vaddpd  %ymm2,%ymm0,%ymm0
    mov     %rdx,%rcx
    sub     $4,%rcx
    cmp     %rax,%rcx
    jl      .Ldot_h
.Ldot_v4:
    vmovupd (%rdi,%rax,8),%ymm1
    vmulpd  (%rsi,%rax,8),%ymm1,%ymm1
    vaddpd  %ymm1,%ymm0,%ymm0
    add     $4,%rax
    cmp     %rax,%rcx
    jge     .Ldot_v4
.Ldot_h:
    vextractf128 $1,%ymm0,%xmm1
    vaddpd  %xmm1,%xmm0,%xmm0
    vunpckhpd %xmm0,%xmm0,%xmm1
    vaddsd  %xmm1,%xmm0,%xmm0
    cmp     %rdx,%rax
    jge     .Ldot_d
.Ldot_s:
    vmovsd  (%rdi,%rax,8),%xmm1
    vmulsd  (%rsi,%rax,8),%xmm1,%xmm1
    vaddsd  %xmm1,%xmm0,%xmm0
    inc     %rax
    cmp     %rdx,%rax
    jl      .Ldot_s
.Ldot_d:
    ret

# =====================================================================
# .Laxpy :  y += alpha*x
#   rdi = y, rsi = x, rdx = n, xmm0 = alpha
# =====================================================================
.Laxpy:
    vbroadcastsd %xmm0,%ymm3
    xor     %rax,%rax
    mov     %rdx,%rcx
    sub     $4,%rcx
    js      .Lax_t
.Lax_v:
    vmovupd (%rsi,%rax,8),%ymm1
    vmulpd  %ymm3,%ymm1,%ymm1
    vaddpd  (%rdi,%rax,8),%ymm1,%ymm1
    vmovupd %ymm1,(%rdi,%rax,8)
    add     $4,%rax
    cmp     %rax,%rcx
    jge     .Lax_v
.Lax_t:
    cmp     %rdx,%rax
    jge     .Lax_d
.Lax_s:
    vmovsd  (%rsi,%rax,8),%xmm1
    vmulsd  %xmm0,%xmm1,%xmm1
    vaddsd  (%rdi,%rax,8),%xmm1,%xmm1
    vmovsd  %xmm1,(%rdi,%rax,8)
    inc     %rax
    cmp     %rdx,%rax
    jl      .Lax_s
.Lax_d:
    ret

# =====================================================================
# .Lxpby :  p = r + beta*p
#   rdi = p, rsi = r, rdx = n, xmm0 = beta
# =====================================================================
.Lxpby:
    vbroadcastsd %xmm0,%ymm3
    xor     %rax,%rax
    mov     %rdx,%rcx
    sub     $4,%rcx
    js      .Lxp_t
.Lxp_v:
    vmovupd (%rdi,%rax,8),%ymm1
    vmulpd  %ymm3,%ymm1,%ymm1
    vaddpd  (%rsi,%rax,8),%ymm1,%ymm1
    vmovupd %ymm1,(%rdi,%rax,8)
    add     $4,%rax
    cmp     %rax,%rcx
    jge     .Lxp_v
.Lxp_t:
    cmp     %rdx,%rax
    jge     .Lxp_d
.Lxp_s:
    vmovsd  (%rdi,%rax,8),%xmm1
    vmulsd  %xmm0,%xmm1,%xmm1
    vaddsd  (%rsi,%rax,8),%xmm1,%xmm1
    vmovsd  %xmm1,(%rdi,%rax,8)
    inc     %rax
    cmp     %rdx,%rax
    jl      .Lxp_s
.Lxp_d:
    ret

    .size cg,.-cg

    .section .rodata
    .align 32
.Lsix:
    .double 6.0
.Lneg:
    .quad 0x8000000000000000
    .quad 0
