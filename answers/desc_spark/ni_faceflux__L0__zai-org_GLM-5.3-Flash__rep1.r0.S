# ni_faceflux --- x86-64, GNU assembler, AT&T syntax, System V ABI
# Only SSE2 scalar instructions are used (AVX/AVX2 permitted, AVX-512 not used).

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function
    .p2align 4

# ---------------------------------------------------------------------------
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# rdi=n  rsi=q  rdx=shock  rcx=hybrid  xmm0=tiny  xmm1=smalldens
# xmm2=smallpres  xmm3=cvisc  r8=flux
# ---------------------------------------------------------------------------
ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $296, %rsp                 # keeps rsp 16-byte aligned

    # ---- stack layout ----------------------------------------------------
    #   0(%rsp)  tiny        8(%rsp)  smalldens   16(%rsp) smallpres
    #  24(%rsp)  cvisc      32(%rsp) prevp[7]     88(%rsp) qm[7]
    # 144(%rsp)  qp[7]     200(%rsp) ua[5]      240(%rsp) ub[5]
    # 280(%rsp)  n
    # -----------------------------------------------------------------------
    mov  %rdi, 280(%rsp)            # n
    movsd %xmm0, 0(%rsp)            # tiny
    movsd %xmm1, 8(%rsp)            # smalldens
    movsd %xmm2, 16(%rsp)           # smallpres
    movsd %xmm3, 24(%rsp)           # cvisc
    mov  %rcx, %r15                 # hybrid
    mov  %rdx, %r13                 # shock
    mov  %r8,  %r14                 # running face pointer (flux)
    lea  168(%rsi), %r12            # qbase: Q(i,v) = r12 + 56*i + 8*v
    lea  -56(%r12), %rbp            # pc = &Q(-1,0)
    mov  $-1, %rbx                  # c = -1

.Lm_loop:
    # ---- reconstruct(q, c, flattening(q,c), ...) --------------------------
    mov  %rbp, %rdi
    call ni_ff_flatten              # xmm0 = f
    mov  %rbp, %rdi                 # p = &Q(c,0)
    lea  88(%rsp), %rsi             # qm
    lea  144(%rsp), %rdx            # qp
    movsd 8(%rsp), %xmm1            # smalldens
    movsd 16(%rsp), %xmm2           # smallpres
    call ni_ff_reconstruct

    test %rbx, %rbx
    js   .Lm_facedone               # c < 0: no face to compute

    # ---- hll = hybrid && (shock[c] || shock[c+1]) -------------------------
    xor  %edx, %edx
    test %r15, %r15
    jz   .Lm_callri
    mov  (%r13,%rbx,8), %rax
    or   8(%r13,%rbx,8), %rax
    jz   .Lm_callri
    mov  $1, %edx
.Lm_callri:
    lea  32(%rsp), %rdi             # L = prevp
    lea  88(%rsp), %rsi             # R = qm
    movsd 0(%rsp), %xmm0            # tiny
    mov  %r14, %rcx                 # F = flux + 5*c
    call ni_ff_riemann

    # ---- artificial viscosity contribution --------------------------------
    movsd 24(%rsp), %xmm0           # cvisc
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je   .Lm_nocv                   # cvisc == 0
    movsd -48(%rbp), %xmm1          # a[VELX]  (a = &Q(c-1,0))
    subsd 8(%rbp), %xmm1            # d = a_vx - b_vx
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe  .Lm_nocv                   # d <= 0 -> adds nothing
    lea  -56(%rbp), %rdi            # a
    lea  200(%rsp), %rsi            # ua
    call ni_ff_cons
    mov  %rbp, %rdi                 # b = &Q(c,0)
    lea  240(%rsp), %rsi            # ub
    call ni_ff_cons
    movsd 24(%rsp), %xmm0           # cvisc
    movsd -48(%rbp), %xmm1          # recompute d (clobbered by cons)
    subsd 8(%rbp), %xmm1
    mulsd %xmm1, %xmm0              # nu
    movsd 200(%rsp), %xmm1
    subsd 240(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r14), %xmm1
    movsd %xmm1, (%r14)
    movsd 208(%rsp), %xmm1
    subsd 248(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 8(%r14), %xmm1
    movsd %xmm1, 8(%r14)
    movsd 216(%rsp), %xmm1
    subsd 256(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 16(%r14), %xmm1
    movsd %xmm1, 16(%r14)
    movsd 224(%rsp), %xmm1
    subsd 264(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 24(%r14), %xmm1
    movsd %xmm1, 24(%r14)
    movsd 232(%rsp), %xmm1
    subsd 272(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r14), %xmm1
    movsd %xmm1, 32(%r14)
.Lm_nocv:
    add  $40, %r14                  # next face

.Lm_facedone:
    # ---- prevp = qp -------------------------------------------------------
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 80(%rsp)

    add  $56, %rbp                  # pc = &Q(c+1,0)
    add  $1, %rbx                   # c++
    mov  280(%rsp), %rax
    cmp  %rax, %rbx
    jle  .Lm_loop                   # while (c <= n)

    add  $296, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

# ---------------------------------------------------------------------------
# flattening: rdi = &Q(i,0)  ->  xmm0 = f
# ---------------------------------------------------------------------------
ni_ff_flatten:
    movsd 88(%rdi), %xmm0           # Q(i+1,PRES)
    subsd -24(%rdi), %xmm0          # - Q(i-1,PRES)              -> dp
    movsd 144(%rdi), %xmm1          # Q(i+2,PRES)
    subsd -80(%rdi), %xmm1          # - Q(i-2,PRES)              -> dp2
    movapd LAbMask(%rip), %xmm2
    andpd %xmm2, %xmm0              # |dp|
    andpd %xmm2, %xmm1              # |dp2|
    movsd %xmm0, %xmm3              # b = |dp|
    maxsd LC1e99(%rip), %xmm1       # max(|dp2|, 1e-99)
    divsd %xmm1, %xmm3              # b
    movsd 40(%rdi), %xmm4           # gamma
    mulsd 32(%rdi), %xmm4           # gamma*pres
    divsd %xmm4, %xmm0              # z
    movsd LC085(%rip), %xmm5
    subsd %xmm3, %xmm5              # 0.85 - b
    divsd LC010(%rip), %xmm5        # a
    minsd LOne(%rip), %xmm5
    maxsd LZero(%rip), %xmm5        # a = clamp(a, 0, 1)
    movsd LOne(%rip), %xmm6         # f = 1.0
    movsd 64(%rdi), %xmm7           # Q(i+1,VELX)
    comisd 8(%rdi), %xmm7           # vs Q(i,VELX)
    jnb  .Lf_skip
    movsd LC075(%rip), %xmm2
    subsd %xmm0, %xmm2              # 0.75 - z
    divsd LC050(%rip), %xmm2        # fz
    minsd LOne(%rip), %xmm2
    maxsd %xmm5, %xmm2              # f = max(a, fz)
    movapd %xmm2, %xmm6
.Lf_skip:
    minsd LOne(%rip), %xmm6         # f = min(f, 1.0)
    movapd %xmm6, %xmm0
    ret

# ---------------------------------------------------------------------------
# reconstruct: rdi=&Q(i,0), xmm0=f, xmm1=smalldens, xmm2=smallpres,
#              rsi=qm[7], rdx=qp[7]
# stack: s0..s4 @0..32, cp@40..56, cm@64..80, b@88..104, tau@112,
#        w@120..136, sum@144, up@168, um@176
# ---------------------------------------------------------------------------
ni_ff_reconstruct:
    push %rbp
    mov  %rsp, %rbp
    sub  $192, %rsp
    mov  %rsi, %r8                  # running qm pointer
    mov  %rdx, %r9                  # running qp pointer
    mov  $7, %ecx                   # component counter

.Lrc_loop:
    # ---- load stencil s0..s4 ---------------------------------------------
    movsd -112(%rdi), %xmm3
    movsd %xmm3, 0(%rsp)            # s0
    movsd -56(%rdi), %xmm3
    movsd %xmm3, 8(%rsp)            # s1
    movsd 0(%rdi), %xmm3
    movsd %xmm3, 16(%rsp)           # s2
    movsd 56(%rdi), %xmm3
    movsd %xmm3, 24(%rsp)           # s3
    movsd 112(%rdi), %xmm3
    movsd %xmm3, 32(%rsp)           # s4

    # ---- cp1 = (2s0 - 7s1 + 11s2)/6 ---------------------------------------
    movsd 0(%rsp), %xmm3
    addsd %xmm3, %xmm3
    movsd 8(%rsp), %xmm4
    mulsd LSeven(%rip), %xmm4
    subsd %xmm4, %xmm3
    movsd 16(%rsp), %xmm4
    mulsd LEleven(%rip), %xmm4
    addsd %xmm4, %xmm3
    divsd LSix(%rip), %xmm3
    movsd %xmm3, 40(%rsp)           # cp1
    # ---- cp2 = (-s1 + 5s2 + 2s3)/6 ----------------------------------------
    movsd 8(%rsp), %xmm3
    mulsd LNegOne(%rip), %xmm3
    movsd 16(%rsp), %xmm4
    mulsd LFive(%rip), %xmm4
    addsd %xmm4, %xmm3
    movsd 24(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    divsd LSix(%rip), %xmm3
    movsd %xmm3, 48(%rsp)           # cp2
    # ---- cp3 = (2s2 + 5s3 - s4)/6 -----------------------------------------
    movsd 16(%rsp), %xmm3
    addsd %xmm3, %xmm3
    movsd 24(%rsp), %xmm4
    mulsd LFive(%rip), %xmm4
    addsd %xmm4, %xmm3
    subsd 32(%rsp), %xmm3
    divsd LSix(%rip), %xmm3
    movsd %xmm3, 56(%rsp)           # cp3
    # ---- cm1 = (-s0 + 5s1 + 2s2)/6 ----------------------------------------
    movsd 0(%rsp), %xmm3
    mulsd LNegOne(%rip), %xmm3
    movsd 8(%rsp), %xmm4
    mulsd LFive(%rip), %xmm4
    addsd %xmm4, %xmm3
    movsd 16(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    divsd LSix(%rip), %xmm3
    movsd %xmm3, 64(%rsp)           # cm1
    # ---- cm2 = (2s1 + 5s2 - s3)/6 -----------------------------------------
    movsd 8(%rsp), %xmm3
    addsd %xmm3, %xmm3
    movsd 16(%rsp), %xmm4
    mulsd LFive(%rip), %xmm4
    addsd %xmm4, %xmm3
    subsd 24(%rsp), %xmm3
    divsd LSix(%rip), %xmm3
    movsd %xmm3, 72(%rsp)           # cm2
    # ---- cm3 = (11s2 - 7s3 + 2s4)/6 ---------------------------------------
    movsd 16(%rsp), %xmm3
    mulsd LEleven(%rip), %xmm3
    movsd 24(%rsp), %xmm4
    mulsd LSeven(%rip), %xmm4
    subsd %xmm4, %xmm3
    movsd 32(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    divsd LSix(%rip), %xmm3
    movsd %xmm3, 80(%rsp)           # cm3

    # ---- b1 = 13/12*t^2 + 0.25*u^2, t=s0-2s1+s2, u=s0-4s1+3s2 --------------
    movsd 0(%rsp), %xmm3
    movsd 8(%rsp), %xmm4
    addsd %xmm4, %xmm4              # 2*s1
    subsd %xmm4, %xmm3
    addsd 16(%rsp), %xmm3           # t
    movsd 0(%rsp), %xmm5
    movsd 8(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm4              # 4*s1
    subsd %xmm4, %xmm5
    movsd 16(%rsp), %xmm6
    addsd %xmm6, %xmm6              # 2*s2
    addsd 16(%rsp), %xmm6           # 3*s2
    addsd %xmm6, %xmm5              # u
    mulsd %xmm3, %xmm3
    mulsd LC13_12(%rip), %xmm3
    mulsd %xmm5, %xmm5
    mulsd LQuarter(%rip), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 88(%rsp)           # b1
    # ---- b2, t=s1-2s2+s3, u=s1-s3 -----------------------------------------
    movsd 8(%rsp), %xmm3
    movsd 16(%rsp), %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    addsd 24(%rsp), %xmm3           # t
    movsd 8(%rsp), %xmm5
    subsd 24(%rsp), %xmm5           # u
    mulsd %xmm3, %xmm3
    mulsd LC13_12(%rip), %xmm3
    mulsd %xmm5, %xmm5
    mulsd LQuarter(%rip), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 96(%rsp)           # b2
    # ---- b3, t=s2-2s3+s4, u=3s2-4s3+s4 ------------------------------------
    movsd 16(%rsp), %xmm3
    movsd 24(%rsp), %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    addsd 32(%rsp), %xmm3           # t
    movsd 16(%rsp), %xmm5
    addsd %xmm5, %xmm5
    addsd 16(%rsp), %xmm5           # 3*s2
    movsd 24(%rsp), %xmm4
    addsd %xmm4, %xmm4
    addsd %xmm4, %xmm4              # 4*s3
    subsd %xmm4, %xmm5
    addsd 32(%rsp), %xmm5           # u
    mulsd %xmm3, %xmm3
    mulsd LC13_12(%rip), %xmm3
    mulsd %xmm5, %xmm5
    mulsd LQuarter(%rip), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 104(%rsp)          # b3

    # ---- tau = |b1 - b3| ---------------------------------------------------
    movsd 88(%rsp), %xmm3
    subsd 104(%rsp), %xmm3
    movapd LAbMask(%rip), %xmm4
    andpd %xmm4, %xmm3
    movsd %xmm3, 112(%rsp)          # tau
    # ---- b1 = 1 + tau/(b1 + 1e-36)  (and b2, b3) --------------------------
    movsd 88(%rsp), %xmm3
    addsd LC1e36(%rip), %xmm3
    movsd 112(%rsp), %xmm4
    divsd %xmm3, %xmm4
    addsd LOne(%rip), %xmm4
    movsd %xmm4, 88(%rsp)
    movsd 96(%rsp), %xmm3
    addsd LC1e36(%rip), %xmm3
    movsd 112(%rsp), %xmm4
    divsd %xmm3, %xmm4
    addsd LOne(%rip), %xmm4
    movsd %xmm4, 96(%rsp)
    movsd 104(%rsp), %xmm3
    addsd LC1e36(%rip), %xmm3
    movsd 112(%rsp), %xmm4
    divsd %xmm3, %xmm4
    addsd LOne(%rip), %xmm4
    movsd %xmm4, 104(%rsp)

    # ---- up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 -------------------------------
    movsd 88(%rsp), %xmm3
    mulsd LCw1(%rip), %xmm3
    movsd %xmm3, 120(%rsp)
    movsd 96(%rsp), %xmm3
    mulsd LCw6(%rip), %xmm3
    movsd %xmm3, 128(%rsp)
    movsd 104(%rsp), %xmm3
    mulsd LCw3(%rip), %xmm3
    movsd %xmm3, 136(%rsp)
    movsd 120(%rsp), %xmm3
    addsd 128(%rsp), %xmm3
    addsd 136(%rsp), %xmm3
    movsd %xmm3, 144(%rsp)          # sum
    # ---- up = (w1/sum)cp1 + (w2/sum)cp2 + (w3/sum)cp3 ----------------------
    movsd 120(%rsp), %xmm3
    divsd 144(%rsp), %xmm3
    mulsd 40(%rsp), %xmm3
    movsd 128(%rsp), %xmm4
    divsd 144(%rsp), %xmm4
    mulsd 48(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 136(%rsp), %xmm4
    divsd 144(%rsp), %xmm4
    mulsd 56(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 168(%rsp)          # up
    # ---- um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 -------------------------------
    movsd 88(%rsp), %xmm3
    mulsd LCw3(%rip), %xmm3
    movsd %xmm3, 120(%rsp)
    movsd 96(%rsp), %xmm3
    mulsd LCw6(%rip), %xmm3
    movsd %xmm3, 128(%rsp)
    movsd 104(%rsp), %xmm3
    mulsd LCw1(%rip), %xmm3
    movsd %xmm3, 136(%rsp)
    movsd 120(%rsp), %xmm3
    addsd 128(%rsp), %xmm3
    addsd 136(%rsp), %xmm3
    movsd %xmm3, 144(%rsp)          # sum
    # ---- um = (w1/sum)cm1 + (w2/sum)cm2 + (w3/sum)cm3 ----------------------
    movsd 120(%rsp), %xmm3
    divsd 144(%rsp), %xmm3
    mulsd 64(%rsp), %xmm3
    movsd 128(%rsp), %xmm4
    divsd 144(%rsp), %xmm4
    mulsd 72(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd 136(%rsp), %xmm4
    divsd 144(%rsp), %xmm4
    mulsd 80(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 176(%rsp)          # um

    # ---- um = f*um + (1-f)*s2 ----------------------------------------------
    mulsd %xmm0, %xmm3              # f*um
    movsd LOne(%rip), %xmm4
    subsd %xmm0, %xmm4              # 1-f
    mulsd 16(%rsp), %xmm4           # (1-f)*s2
    addsd %xmm4, %xmm3
    movsd %xmm3, 176(%rsp)
    # ---- up = f*up + (1-f)*s2 ----------------------------------------------
    movsd 168(%rsp), %xmm3
    mulsd %xmm0, %xmm3
    movsd LOne(%rip), %xmm4
    subsd %xmm0, %xmm4
    mulsd 16(%rsp), %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, 168(%rsp)

    # ---- if ((up-s2)*(s2-um) <= 0) um = up = s2 ----------------------------
    movsd 168(%rsp), %xmm3
    subsd 16(%rsp), %xmm3           # up - s2
    movsd 16(%rsp), %xmm4
    subsd 176(%rsp), %xmm4          # s2 - um
    mulsd %xmm4, %xmm3
    pxor %xmm5, %xmm5
    comisd %xmm5, %xmm3
    jbe  .Lrc_flat
    jmp  .Lrc_store
.Lrc_flat:
    movsd 16(%rsp), %xmm3           # s2
    movsd %xmm3, 176(%rsp)
    movsd %xmm3, 168(%rsp)
.Lrc_store:
    movsd 176(%rsp), %xmm3
    movsd %xmm3, (%r8)              # qm[v] = um
    movsd 168(%rsp), %xmm3
    movsd %xmm3, (%r9)              # qp[v] = up

    add  $8, %rdi
    add  $8, %r8
    add  $8, %r9
    dec  %ecx
    jnz  .Lrc_loop

    # ---- floor density and pressure ----------------------------------------
    movsd (%rsi), %xmm3
    maxsd %xmm1, %xmm3              # qm[DENS] = max(qm[DENS], smalldens)
    movsd %xmm3, (%rsi)
    movsd 32(%rsi), %xmm3
    maxsd %xmm2, %xmm3              # qm[PRES]
    movsd %xmm3, 32(%rsi)
    movsd (%rdx), %xmm3
    maxsd %xmm1, %xmm3
    movsd %xmm3, (%rdx)
    movsd 32(%rdx), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm3, 32(%rdx)
    leave
    ret

# ---------------------------------------------------------------------------
# cons: rdi = q[7] (primitive), rsi = u[5] (conservative)
# ---------------------------------------------------------------------------
ni_ff_cons:
    movsd (%rdi), %xmm0             # density
    movsd 8(%rdi), %xmm1            # vx
    movsd 16(%rdi), %xmm2           # vy
    movsd 24(%rdi), %xmm3           # vz
    movsd %xmm0, (%rsi)             # u0
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, 8(%rsi)            # u1
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm4, 16(%rsi)           # u2
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 24(%rsi)           # u3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1              # vx^2+vy^2+vz^2
    mulsd LHalf(%rip), %xmm1
    mulsd %xmm0, %xmm1
    addsd 48(%rdi), %xmm1           # + rhoe
    movsd %xmm1, 32(%rsi)           # u4
    ret

# ---------------------------------------------------------------------------
# phys: rdi = q, rsi = u, rdx = f[5]
# ---------------------------------------------------------------------------
ni_ff_phys:
    movsd 8(%rdi), %xmm0            # vx
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    movsd 8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rdx)
    movsd 16(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdx)
    movsd 24(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdx)
    movsd 32(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdx)
    movsd 8(%rdx), %xmm1
    addsd 32(%rdi), %xmm1           # + pressure
    movsd %xmm1, 8(%rdx)
    movsd 32(%rsi), %xmm1
    addsd 32(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdx)           # (E + p)*vx
    ret

# ---------------------------------------------------------------------------
# star: rdi=q, rsi=u, xmm0=bound, xmm1=contact, xmm2=pstar, rcx=us[5]
# ---------------------------------------------------------------------------
ni_ff_star:
    movsd 8(%rdi), %xmm3            # vx
    movsd %xmm0, %xmm4
    subsd %xmm3, %xmm4              # numer = bound - vx
    subsd %xmm1, %xmm0              # denom = bound - contact
    movsd (%rdi), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    movsd %xmm5, (%rcx)             # us0
    movsd 16(%rsi), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    movsd %xmm5, 16(%rcx)           # us2
    movsd 24(%rsi), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    movsd %xmm5, 24(%rcx)           # us3
    movsd (%rcx), %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%rcx)            # us1 = us0*contact
    movsd 32(%rsi), %xmm5
    mulsd %xmm4, %xmm5              # u4*numer
    mulsd %xmm1, %xmm2              # pstar*contact
    addsd %xmm2, %xmm5
    movsd 32(%rdi), %xmm6           # pressure
    mulsd %xmm3, %xmm6              # p*vx
    subsd %xmm6, %xmm5
    divsd %xmm0, %xmm5
    movsd %xmm5, 32(%rcx)           # us4
    ret

# ---------------------------------------------------------------------------
# riemann: rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F
# stack: ul@0, ur@40, fl@80, fr@120, us@160, tiny@200, sl@208, sr@216
# ---------------------------------------------------------------------------
ni_ff_riemann:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    sub  $224, %rsp
    movsd %xmm0, 200(%rsp)          # tiny
    mov  %edx, %ebx                 # hll
    mov  %rdi, %r12                 # L
    mov  %rsi, %r13                 # R
    mov  %rcx, %r14                 # F

    # m = min(L_dens, R_dens, L_pres, R_pres)
    movsd (%r12), %xmm0
    minsd (%r13), %xmm0
    minsd 32(%r12), %xmm0
    minsd 32(%r13), %xmm0
    comisd 200(%rsp), %xmm0
    jb   .Lri_zero                  # m < tiny -> zero flux

    # al = sqrt(gammaL*pL/dL), ar = sqrt(gammaR*pR/dR)
    movsd 40(%r12), %xmm1
    mulsd 32(%r12), %xmm1
    divsd (%r12), %xmm1
    sqrtsd %xmm1, %xmm1             # al
    movsd 40(%r13), %xmm2
    mulsd 32(%r13), %xmm2
    divsd (%r13), %xmm2
    sqrtsd %xmm2, %xmm2             # ar
    # sl = min(vxL-al, vxR-ar), sr = max(vxL+al, vxR+ar)
    movsd 8(%r12), %xmm3
    subsd %xmm1, %xmm3
    movsd 8(%r13), %xmm4
    subsd %xmm2, %xmm4
    minsd %xmm4, %xmm3              # sl
    movsd 8(%r12), %xmm5
    addsd %xmm1, %xmm5
    movsd 8(%r13), %xmm4
    addsd %xmm2, %xmm4
    maxsd %xmm4, %xmm5              # sr
    movsd %xmm3, 208(%rsp)
    movsd %xmm5, 216(%rsp)

    # cons(L, ul); cons(R, ur); phys(L, ul, fl); phys(R, ur, fr)
    mov  %r12, %rdi
    lea  0(%rsp), %rsi
    call ni_ff_cons
    mov  %r13, %rdi
    lea  40(%rsp), %rsi
    call ni_ff_cons
    mov  %r12, %rdi
    lea  0(%rsp), %rsi
    lea  80(%rsp), %rdx
    call ni_ff_phys
    mov  %r13, %rdi
    lea  40(%rsp), %rsi
    lea  120(%rsp), %rdx
    call ni_ff_phys

    test %ebx, %ebx
    jnz  .Lri_hll

    # ------------------ non-HLL (exact Riemann) --------------------------
    movsd 208(%rsp), %xmm3          # sl
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm3
    jae  .Lri_copyfl                # sl >= 0
    movsd 216(%rsp), %xmm5          # sr
    comisd %xmm4, %xmm5
    jb   .Lri_copyfr                # sr < 0
    # star region
    movsd 208(%rsp), %xmm0
    subsd 8(%r12), %xmm0
    mulsd (%r12), %xmm0             # lm
    movsd 216(%rsp), %xmm1
    subsd 8(%r13), %xmm1
    mulsd (%r13), %xmm1             # rm
    movsd %xmm1, %xmm2
    mulsd 8(%r13), %xmm2            # rm*vxR
    movsd %xmm0, %xmm3
    mulsd 8(%r12), %xmm3            # lm*vxL
    subsd %xmm3, %xmm2
    addsd 32(%r12), %xmm2           # + pL
    subsd 32(%r13), %xmm2           # - pR
    subsd %xmm0, %xmm1              # rm - lm
    divsd %xmm1, %xmm2              # contact
    movsd %xmm2, %xmm3
    subsd 8(%r12), %xmm3
    mulsd %xmm0, %xmm3
    addsd 32(%r12), %xmm3           # pstar
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm2
    jb   .Lri_starR                 # contact < 0
    # star(L, ul, sl, contact, pstar, us)
    mov  %r12, %rdi
    lea  0(%rsp), %rsi
    movsd 208(%rsp), %xmm0          # sl
    movapd %xmm2, %xmm1             # contact
    movapd %xmm3, %xmm2             # pstar
    lea  160(%rsp), %rcx
    call ni_ff_star
    movsd 208(%rsp), %xmm0          # sl
    movsd 160(%rsp), %xmm7
    subsd 0(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 80(%rsp), %xmm7
    movsd %xmm7, (%r14)
    movsd 168(%rsp), %xmm7
    subsd 8(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 88(%rsp), %xmm7
    movsd %xmm7, 8(%r14)
    movsd 176(%rsp), %xmm7
    subsd 16(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 96(%rsp), %xmm7
    movsd %xmm7, 16(%r14)
    movsd 184(%rsp), %xmm7
    subsd 24(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 104(%rsp), %xmm7
    movsd %xmm7, 24(%r14)
    movsd 192(%rsp), %xmm7
    subsd 32(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 112(%rsp), %xmm7
    movsd %xmm7, 32(%r14)
    jmp  .Lri_done
.Lri_starR:
    # star(R, ur, sr, contact, pstar, us)
    mov  %r13, %rdi
    lea  40(%rsp), %rsi
    movsd 216(%rsp), %xmm0          # sr
    movapd %xmm2, %xmm1             # contact
    movapd %xmm3, %xmm2             # pstar
    lea  160(%rsp), %rcx
    call ni_ff_star
    movsd 216(%rsp), %xmm0          # sr
    movsd 160(%rsp), %xmm7
    subsd 40(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 120(%rsp), %xmm7
    movsd %xmm7, (%r14)
    movsd 168(%rsp), %xmm7
    subsd 48(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 128(%rsp), %xmm7
    movsd %xmm7, 8(%r14)
    movsd 176(%rsp), %xmm7
    subsd 56(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 136(%rsp), %xmm7
    movsd %xmm7, 16(%r14)
    movsd 184(%rsp), %xmm7
    subsd 64(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 144(%rsp), %xmm7
    movsd %xmm7, 24(%r14)
    movsd 192(%rsp), %xmm7
    subsd 72(%rsp), %xmm7
    mulsd %xmm0, %xmm7
    addsd 152(%rsp), %xmm7
    movsd %xmm7, 32(%r14)
    jmp  .Lri_done

    # ------------------ HLL ------------------------------
.Lri_hll:
    movsd 208(%rsp), %xmm3          # sl
    pxor %xmm4, %xmm4
    comisd %xmm4, %xmm3
    ja   .Lri_copyfl                # sl > 0
    movsd 216(%rsp), %xmm5          # sr
    comisd %xmm4, %xmm5
    jb   .Lri_copyfr                # sr < 0
    movsd 216(%rsp), %xmm6
    mulsd 208(%rsp), %xmm6          # sr*sl
    # v = 0
    movsd 216(%rsp), %xmm7
    mulsd 80(%rsp), %xmm7           # sr*fl
    movsd 208(%rsp), %xmm0
    mulsd 120(%rsp), %xmm0          # sl*fr
    subsd %xmm0, %xmm7
    movsd 40(%rsp), %xmm0
    subsd 0(%rsp), %xmm0            # ur - ul
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm7
    movsd 216(%rsp), %xmm0
    subsd 208(%rsp), %xmm0          # sr - sl
    divsd %xmm0, %xmm7
    movsd %xmm7, (%r14)
    # v = 1
    movsd 216(%rsp), %xmm7
    mulsd 88(%rsp), %xmm7
    movsd 208(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    subsd %xmm0, %xmm7
    movsd 48(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm7
    movsd 216(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    divsd %xmm0, %xmm7
    movsd %xmm7, 8(%r14)
    # v = 2
    movsd 216(%rsp), %xmm7
    mulsd 96(%rsp), %xmm7
    movsd 208(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    subsd %xmm0, %xmm7
    movsd 56(%rsp), %xmm0
    subsd 16(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm7
    movsd 216(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    divsd %xmm0, %xmm7
    movsd %xmm7, 16(%r14)
    # v = 3
    movsd 216(%rsp), %xmm7
    mulsd 104(%rsp), %xmm7
    movsd 208(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    subsd %xmm0, %xmm7
    movsd 64(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm7
    movsd 216(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    divsd %xmm0, %xmm7
    movsd %xmm7, 24(%r14)
    # v = 4
    movsd 216(%rsp), %xmm7
    mulsd 112(%rsp), %xmm7
    movsd 208(%rsp), %xmm0
    mulsd 152(%rsp), %xmm0
    subsd %xmm0, %xmm7
    movsd 72(%rsp), %xmm0
    subsd 32(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm7
    movsd 216(%rsp), %xmm0
    subsd 208(%rsp), %xmm0
    divsd %xmm0, %xmm7
    movsd %xmm7, 32(%r14)
    jmp  .Lri_done

.Lri_copyfl:
    movsd 80(%rsp), %xmm0
    movsd %xmm0, (%r14)
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 96(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 104(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp  .Lri_done
.Lri_copyfr:
    movsd 120(%rsp), %xmm0
    movsd %xmm0, (%r14)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 32(%r14)
    jmp  .Lri_done

.Lri_zero:
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)

.Lri_done:
    add  $224, %rsp
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

# ---------------------------------------------------------------------------
    .section .rodata
    .align 16
LAbMask:   .quad 0x7fffffffffffffff
           .quad 0x7fffffffffffffff
LOne:      .double 1.0
LZero:     .double 0.0
LNegOne:   .double -1.0
LHalf:     .double 0.5
LQuarter:  .double 0.25
LC13_12:   .quad 0x3ff1555555555555    # 13.0/12.0 (correctly rounded)
LSix:      .double 6.0
LSeven:    .double 7.0
LFive:     .double 5.0
LEleven:   .double 11.0
LC1e99:    .double 1e-99
LC1e36:    .double 1e-36
LC085:     .double 0.85
LC010:     .double 0.10
LC075:     .double 0.75
LC050:     .double 0.50
LCw1:      .double 0.1
LCw6:      .double 0.6
LCw3:      .double 0.3

    .section .note.GNU-stack,"",@progbits
