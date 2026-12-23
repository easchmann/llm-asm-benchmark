# ni_faceflux - x86-64 GNU as, AT&T syntax, System V ABI
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux);
#
# Register use (callee-saved, preserved):
#   r12 = q, r13 = shock, r14 = flux, r15 = n, rbx = hybrid, rbp = fixed frame
# Stack:
#   fixed frame (1024 bytes) at rbp, record array (128*(n+2) bytes) at rsp.
#   Record j (cell c = j-1) layout:
#     +0          flat[c]
#     +8 .. +56   left[c][0..6]
#     +64 .. +112 right[c][0..6]

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15              # n
    mov %rsi, %r12              # q
    mov %rdx, %r13              # shock
    mov %rcx, %rbx              # hybrid
    mov %r8,  %r14              # flux

    sub $1024, %rsp
    mov %rsp, %rbp              # fixed frame base
    movsd %xmm0, 0(%rbp)        # tiny
    movsd %xmm1, 8(%rbp)        # smalldens
    movsd %xmm2, 16(%rbp)       # smallpres
    movsd %xmm3, 24(%rbp)       # cvisc

    lea 2(%r15), %rax           # N2 = n+2
    imul $128, %rax, %rax
    add $128, %rax
    sub %rax, %rsp
    and $-16, %rsp              # record base = rsp

# ---------------------------------------------------------------
# Phase 1: flattening coefficient, record j = c+1, c = -1..n
# ---------------------------------------------------------------
    lea 2(%r15), %r11           # bound N2
    mov %r12, %rax
    add $112, %rax              # rax = &cell(c), c = -1
    mov %rsp, %rdx              # rdx = &record(j)
    xor %r10d, %r10d            # j = 0
p1_loop:
    movsd 88(%rax), %xmm0       # p(c+1)
    subsd -24(%rax), %xmm0      # - p(c-1)
    andpd ABSMASK(%rip), %xmm0  # d1
    movsd 144(%rax), %xmm1      # p(c+2)
    subsd -80(%rax), %xmm1      # - p(c-2)
    andpd ABSMASK(%rip), %xmm1  # d2
    maxsd C_TINY99(%rip), %xmm1 # max(d2, 1e-99)
    movapd %xmm0, %xmm2         # d1 copy
    divsd %xmm1, %xmm0         # b = d1 / max(d2,1e-99)
    movsd C_085(%rip), %xmm3
    subsd %xmm0, %xmm3          # 0.85 - b
    divsd C_010(%rip), %xmm3    # /0.10
    minsd C_ONE(%rip), %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3          # a = max(0, min(1, ...))
    movsd 32(%rax), %xmm5       # p(c)
    mulsd 40(%rax), %xmm5       # gamma(c)*p(c)
    movapd %xmm2, %xmm6
    divsd %xmm5, %xmm6          # z = d1 / (gamma*p)
    movsd 64(%rax), %xmm7       # u(c+1)
    ucomisd 8(%rax), %xmm7      # compare u(c+1) with u(c)
    jae p1_one                  # not (u(c+1) < u(c)) -> g = 1
    movsd C_075(%rip), %xmm8
    subsd %xmm6, %xmm8          # 0.75 - z
    divsd C_05(%rip), %xmm8     # /0.50
    minsd C_ONE(%rip), %xmm8
    maxsd %xmm3, %xmm8          # g = max(a, min(1, ...))
    jmp p1_store
p1_one:
    movsd C_ONE(%rip), %xmm8
p1_store:
    minsd C_ONE(%rip), %xmm8    # flat = min(1, g)
    movsd %xmm8, (%rdx)
    add $56, %rax
    add $128, %rdx
    inc %r10
    cmp %r11, %r10
    jb p1_loop

# ---------------------------------------------------------------
# Phase 2: WENO-style face states, record j = c+1
# ---------------------------------------------------------------
    lea 2(%r15), %r11
    mov %r12, %rax
    add $112, %rax
    mov %rsp, %rdx
    xor %r10d, %r10d
p2_outer:
    xor %r9d, %r9d              # r9 = 8*k
p2_inner:
    # stencil s0..s4 = var k of cells c-2..c+2
    movsd -112(%rax,%r9), %xmm0 # s0
    movsd -56(%rax,%r9), %xmm1  # s1
    movsd (%rax,%r9), %xmm2     # s2
    movsd 56(%rax,%r9), %xmm3   # s3
    movsd 112(%rax,%r9), %xmm4  # s4

    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movapd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    mulsd C_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd C_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd C_6(%rip), %xmm5
    movsd %xmm5, 128(%rbp)

    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movapd %xmm2, %xmm5
    mulsd C_5(%rip), %xmm5
    movapd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm1, %xmm5
    divsd C_6(%rip), %xmm5
    movsd %xmm5, 136(%rbp)

    # R3 = (2*s2 + 5*s3 - s4)/6
    movapd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    mulsd C_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd C_6(%rip), %xmm5
    movsd %xmm5, 144(%rbp)

    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movapd %xmm1, %xmm5
    mulsd C_5(%rip), %xmm5
    movapd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm0, %xmm5
    divsd C_6(%rip), %xmm5
    movsd %xmm5, 152(%rbp)

    # L2 = (2*s1 + 5*s2 - s3)/6
    movapd %xmm1, %xmm5
    addsd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd C_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    divsd C_6(%rip), %xmm5
    movsd %xmm5, 160(%rbp)

    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movapd %xmm2, %xmm5
    mulsd C_11(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd C_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    divsd C_6(%rip), %xmm5
    movsd %xmm5, 168(%rbp)

    # b1 = 13/12*(s0 - 2s1 + s2)^2 + 0.25*(s0 - 4s1 + 3s2)^2
    movapd %xmm1, %xmm5
    addsd %xmm1, %xmm5          # 2*s1
    movapd %xmm0, %xmm6
    subsd %xmm5, %xmm6          # s0 - 2s1
    addsd %xmm2, %xmm6          # t1 in xmm6
    movapd %xmm1, %xmm7
    mulsd C_4(%rip), %xmm7      # 4*s1
    movapd %xmm0, %xmm5
    subsd %xmm7, %xmm5          # s0 - 4s1
    movapd %xmm2, %xmm7
    mulsd C_3(%rip), %xmm7      # 3*s2
    addsd %xmm7, %xmm5          # t2 in xmm5
    mulsd %xmm6, %xmm6
    mulsd C_D1312(%rip), %xmm6
    mulsd %xmm5, %xmm5
    mulsd C_D025(%rip), %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm6, 176(%rbp)      # b1

    # b2 = 13/12*(s1 - 2s2 + s3)^2 + 0.25*(s1 - s3)^2
    movapd %xmm2, %xmm6
    addsd %xmm2, %xmm6          # 2*s2
    movapd %xmm1, %xmm5
    subsd %xmm6, %xmm5         # s1 - 2s2
    addsd %xmm3, %xmm5          # t1 in xmm5
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6          # t2 = s1 - s3
    mulsd %xmm5, %xmm5
    mulsd C_D1312(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd C_D025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 184(%rbp)      # b2

    # b3 = 13/12*(s2 - 2s3 + s4)^2 + 0.25*(3s2 - 4s3 + s4)^2
    movapd %xmm3, %xmm6
    addsd %xmm3, %xmm6          # 2*s3
    movapd %xmm2, %xmm5
    subsd %xmm6, %xmm5         # s2 - 2s3
    addsd %xmm4, %xmm5          # t1 in xmm5
    movapd %xmm3, %xmm6
    mulsd C_4(%rip), %xmm6      # 4*s3
    movapd %xmm2, %xmm7
    mulsd C_3(%rip), %xmm7      # 3*s2
    subsd %xmm6, %xmm7          # 3s2 - 4s3
    addsd %xmm4, %xmm7          # t2 in xmm7
    mulsd %xmm5, %xmm5
    mulsd C_D1312(%rip), %xmm5
    mulsd %xmm7, %xmm7
    mulsd C_D025(%rip), %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, 192(%rbp)      # b3

    # tau = |b1 - b3|; c_k = 1 + tau/(b_k + 1e-36)
    movsd 176(%rbp), %xmm8
    subsd 192(%rbp), %xmm8
    andpd ABSMASK(%rip), %xmm8  # tau

    movsd 176(%rbp), %xmm9
    addsd C_1E36(%rip), %xmm9
    movapd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd C_ONE(%rip), %xmm10   # c1 in xmm10

    movsd 184(%rbp), %xmm9
    addsd C_1E36(%rip), %xmm9
    movapd %xmm8, %xmm11
    divsd %xmm9, %xmm11
    addsd C_ONE(%rip), %xmm11   # c2 in xmm11

    movsd 192(%rbp), %xmm9
    addsd C_1E36(%rip), %xmm9
    movapd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd C_ONE(%rip), %xmm12   # c3 in xmm12

    # right weights (0.1, 0.6, 0.3)*c, normalized
    movapd %xmm10, %xmm13
    mulsd C_D01(%rip), %xmm13
    movapd %xmm11, %xmm14
    mulsd C_D06(%rip), %xmm14
    movapd %xmm12, %xmm15
    mulsd C_D03(%rip), %xmm15
    movapd %xmm13, %xmm9
    addsd %xmm14, %xmm9
    addsd %xmm15, %xmm9
    divsd %xmm9, %xmm13
    divsd %xmm9, %xmm14
    divsd %xmm9, %xmm15
    movsd 128(%rbp), %xmm5      # R1
    mulsd %xmm13, %xmm5
    movsd 136(%rbp), %xmm6      # R2
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5
    movsd 144(%rbp), %xmm6      # R3
    mulsd %xmm15, %xmm6
    addsd %xmm6, %xmm5          # r in xmm5

    # left weights (0.3, 0.6, 0.1)*c, normalized
    movapd %xmm10, %xmm13
    mulsd C_D03(%rip), %xmm13
    movapd %xmm11, %xmm14
    mulsd C_D06(%rip), %xmm14
    movapd %xmm12, %xmm15
    mulsd C_D01(%rip), %xmm15
    movapd %xmm13, %xmm9
    addsd %xmm14, %xmm9
    addsd %xmm15, %xmm9
    divsd %xmm9, %xmm13
    divsd %xmm9, %xmm14
    divsd %xmm9, %xmm15
    movsd 152(%rbp), %xmm7      # L1
    mulsd %xmm13, %xmm7
    movsd 160(%rbp), %xmm6      # L2
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm7
    movsd 168(%rbp), %xmm6      # L3
    mulsd %xmm15, %xmm6
    addsd %xmm6, %xmm7          # l in xmm7

    # blend with s2 using flat, then monotonicity check
    movsd (%rdx), %xmm9         # flat[c]
    movsd C_ONE(%rip), %xmm10
    subsd %xmm9, %xmm10         # 1 - flat
    movsd (%rax,%r9), %xmm11    # s2
    mulsd %xmm11, %xmm10        # (1-flat)*s2
    mulsd %xmm9, %xmm5
    addsd %xmm10, %xmm5         # r
    mulsd %xmm9, %xmm7
    addsd %xmm10, %xmm7         # l

    movapd %xmm5, %xmm12
    subsd %xmm11, %xmm12        # r - s2
    movapd %xmm11, %xmm13
    subsd %xmm7, %xmm13         # s2 - l
    mulsd %xmm13, %xmm12
    xorpd %xmm14, %xmm14
    ucomisd %xmm14, %xmm12
    ja 3f
    movapd %xmm11, %xmm5
    movapd %xmm11, %xmm7
3:
    movsd %xmm7, 8(%rdx,%r9)    # left[c][k]
    movsd %xmm5, 64(%rdx,%r9)   # right[c][k]

    add $8, %r9
    cmp $56, %r9
    jb p2_inner

    # clamp rho (var 0) and p (var 4) in left and right
    movsd 8(%rdx), %xmm0
    maxsd 8(%rbp), %xmm0
    movsd %xmm0, 8(%rdx)
    movsd 40(%rdx), %xmm0
    maxsd 16(%rbp), %xmm0
    movsd %xmm0, 40(%rdx)
    movsd 64(%rdx), %xmm0
    maxsd 8(%rbp), %xmm0
    movsd %xmm0, 64(%rdx)
    movsd 96(%rdx), %xmm0
    maxsd 16(%rbp), %xmm0
    movsd %xmm0, 96(%rdx)

    add $56, %rax
    add $128, %rdx
    inc %r10
    cmp %r11, %r10
    jb p2_outer

# ---------------------------------------------------------------
# Phase 3: Riemann fluxes, viscosity, store. Face f = 0..n.
#   L state = right[f-1] = record f + 64 .. ; R state = left[f] = record f+1 + 8 ..
#   Fixed-frame slots (rbp-relative):
#     256 UL[5], 296 UR[5], 336 FL[5], 376 FR[5], 416 RES[5]
#     456 cL, 464 cR, 472 SL, 480 SR, 488 lm, 496 rm, 504 qs, 512 ps, 520 SK
#     528 Us[5], 576 C_A[5], 616 C_B[5], 656 nu
# ---------------------------------------------------------------
    xor %r10d, %r10d
    mov %rsp, %rdx
face_loop:
    # zero-flux test: min(rho_L, rho_R, p_L, p_R) < tiny
    movsd 0(%rbp), %xmm7        # tiny
    movsd 64(%rdx), %xmm0       # rho_L
    ucomisd %xmm7, %xmm0
    jb zero_flux
    movsd 136(%rdx), %xmm0      # rho_R
    ucomisd %xmm7, %xmm0
    jb zero_flux
    movsd 96(%rdx), %xmm0       # p_L
    ucomisd %xmm7, %xmm0
    jb zero_flux
    movsd 168(%rdx), %xmm0      # p_R
    ucomisd %xmm7, %xmm0
    jb zero_flux

    # U_K and F_K for L (side 0) and R (side 1)
    lea 64(%rdx), %rsi
    lea 256(%rbp), %r8
    lea 336(%rbp), %r11
    xor %r9d, %r9d
side_loop:
    movsd 0(%rsi), %xmm0        # rho
    movsd 8(%rsi), %xmm1        # u
    movsd 16(%rsi), %xmm2       # v
    movsd 24(%rsi), %xmm3       # w
    movsd 32(%rsi), %xmm4       # p
    movsd 48(%rsi), %xmm5       # re
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6          # rho*u
    movapd %xmm0, %xmm7
    mulsd %xmm2, %xmm7          # rho*v
    movapd %xmm0, %xmm8
    mulsd %xmm3, %xmm8          # rho*w
    movapd %xmm1, %xmm9
    mulsd %xmm1, %xmm9          # u*u
    movapd %xmm2, %xmm10
    mulsd %xmm2, %xmm10         # v*v
    addsd %xmm10, %xmm9
    movapd %xmm3, %xmm10
    mulsd %xmm3, %xmm10         # w*w
    addsd %xmm10, %xmm9         # u^2+v^2+w^2
    movsd C_05(%rip), %xmm10
    mulsd %xmm0, %xmm10         # 0.5*rho
    mulsd %xmm9, %xmm10         # 0.5*rho*(sum)
    addsd %xmm5, %xmm10         # + re  -> U4
    movsd %xmm0, 0(%r8)
    movsd %xmm6, 8(%r8)
    movsd %xmm7, 16(%r8)
    movsd %xmm8, 24(%r8)
    movsd %xmm10, 32(%r8)
    # F_K
    movsd %xmm6, 0(%r11)        # rho*u
    movapd %xmm6, %xmm11
    mulsd %xmm1, %xmm11         # rho*u*u
    addsd %xmm4, %xmm11         # + p
    movsd %xmm11, 8(%r11)
    movapd %xmm7, %xmm11
    mulsd %xmm1, %xmm11         # rho*v*u
    movsd %xmm11, 16(%r11)
    movapd %xmm8, %xmm11
    mulsd %xmm1, %xmm11         # rho*w*u
    movsd %xmm11, 24(%r11)
    movapd %xmm10, %xmm11
    addsd %xmm4, %xmm11         # U4 + p
    mulsd %xmm1, %xmm11         # *u
    movsd %xmm11, 32(%r11)
    add $72, %rsi
    add $40, %r8
    add $40, %r11
    inc %r9
    cmp $2, %r9
    jb side_loop

    # wave speeds
    movsd 104(%rdx), %xmm0      # gamma_L
    mulsd 96(%rdx), %xmm0       # *p_L
    divsd 64(%rdx), %xmm0       # /rho_L
    sqrtsd %xmm0, %xmm0         # c_L
    movsd %xmm0, 456(%rbp)
    movsd 176(%rdx), %xmm1      # gamma_R
    mulsd 168(%rdx), %xmm1      # *p_R
    divsd 136(%rdx), %xmm1      # /rho_R
    sqrtsd %xmm1, %xmm1         # c_R
    movsd %xmm1, 464(%rbp)
    movsd 72(%rdx), %xmm2       # u_L
    subsd %xmm0, %xmm2          # u_L - c_L
    movsd 144(%rdx), %xmm3      # u_R
    subsd %xmm1, %xmm3          # u_R - c_R
    minsd %xmm3, %xmm2
    movsd %xmm2, 472(%rbp)      # SL
    movsd 72(%rdx), %xmm4       # u_L
    addsd %xmm0, %xmm4          # u_L + c_L
    movsd 144(%rdx), %xmm5      # u_R
    addsd %xmm1, %xmm5          # u_R + c_R
    maxsd %xmm5, %xmm4
    movsd %xmm4, 480(%rbp)      # SR

    # hybrid selection
    test %rbx, %rbx
    jz nohyb
    mov (%r13,%r10,8), %rax     # shock[f]   (cell f-1)
    test %rax, %rax
    jnz hyb
    mov 8(%r13,%r10,8), %rax    # shock[f+1] (cell f)
    test %rax, %rax
    jnz hyb

nohyb:
    xorpd %xmm1, %xmm1
    movsd 472(%rbp), %xmm0      # SL
    ucomisd %xmm1, %xmm0
    jae use_FL                  # SL >= 0
    movsd 480(%rbp), %xmm2      # SR
    ucomisd %xmm1, %xmm2
    jb use_FR                   # SR < 0
    jmp hllc

hyb:
    xorpd %xmm1, %xmm1
    movsd 472(%rbp), %xmm0      # SL
    ucomisd %xmm1, %xmm0
    ja use_FL                   # SL > 0
    movsd 480(%rbp), %xmm2      # SR
    ucomisd %xmm1, %xmm2
    jb use_FR                   # SR < 0
    movsd 480(%rbp), %xmm2      # SR
    movsd 472(%rbp), %xmm3      # SL
    movapd %xmm2, %xmm4
    mulsd %xmm3, %xmm4          # SR*SL
    movapd %xmm2, %xmm5
    subsd %xmm3, %xmm5          # SR - SL
    xor %ecx, %ecx
hb_loop:
    movsd 336(%rbp,%rcx,8), %xmm0   # F_L[v]
    mulsd %xmm2, %xmm0              # SR*F_L
    movsd 376(%rbp,%rcx,8), %xmm1   # F_R[v]
    mulsd %xmm3, %xmm1              # SL*F_R
    subsd %xmm1, %xmm0              # SR*F_L - SL*F_R
    movsd 296(%rbp,%rcx,8), %xmm6   # U_R[v]
    subsd 256(%rbp,%rcx,8), %xmm6   # - U_L[v]
    mulsd %xmm4, %xmm6              # SR*SL*(U_R-U_L)
    addsd %xmm6, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, 416(%rbp,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jb hb_loop
    jmp visc_check

use_FL:
    xor %ecx, %ecx
uFL_loop:
    movsd 336(%rbp,%rcx,8), %xmm0
    movsd %xmm0, 416(%rbp,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jb uFL_loop
    jmp visc_check

use_FR:
    xor %ecx, %ecx
uFR_loop:
    movsd 376(%rbp,%rcx,8), %xmm0
    movsd %xmm0, 416(%rbp,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jb uFR_loop
    jmp visc_check

# HLLC
hllc:
    movsd 472(%rbp), %xmm1      # SL
    subsd 72(%rdx), %xmm1       # SL - u_L
    mulsd 64(%rdx), %xmm1       # lm = rho_L*(SL-u_L)
    movsd 480(%rbp), %xmm2      # SR
    subsd 144(%rdx), %xmm2      # SR - u_R
    mulsd 136(%rdx), %xmm2      # rm = rho_R*(SR-u_R)
    movsd %xmm1, 488(%rbp)
    movsd %xmm2, 496(%rbp)
    # qs = (rm*u_R - lm*u_L + p_L - p_R)/(rm - lm)
    movapd %xmm2, %xmm3
    mulsd 144(%rdx), %xmm3      # rm*u_R
    movapd %xmm1, %xmm4
    mulsd 72(%rdx), %xmm4       # lm*u_L
    subsd %xmm4, %xmm3
    addsd 96(%rdx), %xmm3       # + p_L
    subsd 168(%rdx), %xmm3      # - p_R
    movapd %xmm2, %xmm5
    subsd %xmm1, %xmm5          # rm - lm
    divsd %xmm5, %xmm3          # qs
    movsd %xmm3, 504(%rbp)
    # ps = lm*(qs - u_L) + p_L
    movapd %xmm3, %xmm6
    subsd 72(%rdx), %xmm6
    mulsd %xmm1, %xmm6
    addsd 96(%rdx), %xmm6       # ps
    movsd %xmm6, 512(%rbp)
    # choose K
    xorpd %xmm7, %xmm7
    ucomisd %xmm7, %xmm3        # qs vs 0
    jb chooseR
    movsd 472(%rbp), %xmm8      # S = SL
    movsd %xmm8, 520(%rbp)
    lea 64(%rdx), %rax          # state_K = L
    lea 256(%rbp), %r8          # U_K = UL
    lea 336(%rbp), %r11         # F_K = FL
    jmp common_K
chooseR:
    movsd 480(%rbp), %xmm8      # S = SR
    movsd %xmm8, 520(%rbp)
    lea 136(%rdx), %rax         # state_K = R
    lea 296(%rbp), %r8          # U_K = UR
    lea 376(%rbp), %r11         # F_K = FR

common_K:
    movsd 520(%rbp), %xmm0      # S
    movsd 8(%rax), %xmm1        # u_K
    movsd 504(%rbp), %xmm9      # qs
    movsd 512(%rbp), %xmm10     # ps
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2          # nk = S - u_K
    movapd %xmm0, %xmm3
    subsd %xmm9, %xmm3          # dk = S - qs
    movsd 0(%rax), %xmm4        # rho_K
    mulsd %xmm2, %xmm4          # rho_K*nk
    divsd %xmm3, %xmm4          # Us0 = rho_K*nk/dk
    movapd %xmm4, %xmm5
    mulsd %xmm9, %xmm5          # Us1 = Us0*qs
    movsd 16(%r8), %xmm6        # U_K[2]
    mulsd %xmm2, %xmm6
    divsd %xmm3, %xmm6          # Us2
    movsd 24(%r8), %xmm7        # U_K[3]
    mulsd %xmm2, %xmm7
    divsd %xmm3, %xmm7          # Us3
    movsd 32(%r8), %xmm8        # U_K[4]
    mulsd %xmm2, %xmm8          # U_K[4]*nk
    movapd %xmm10, %xmm11
    mulsd %xmm9, %xmm11         # ps*qs
    addsd %xmm11, %xmm8
    movsd 32(%rax), %xmm11      # p_K
    mulsd %xmm1, %xmm11         # p_K*u_K
    subsd %xmm11, %xmm8
    divsd %xmm3, %xmm8          # Us4
    movsd %xmm4, 528(%rbp)
    movsd %xmm5, 536(%rbp)
    movsd %xmm6, 544(%rbp)
    movsd %xmm7, 552(%rbp)
    movsd %xmm8, 560(%rbp)
    # F = F_K + S*(Us - U_K)
    xor %ecx, %ecx
commonloop:
    movsd 528(%rbp,%rcx,8), %xmm0
    subsd (%r8,%rcx,8), %xmm0
    mulsd 520(%rbp), %xmm0
    addsd (%r11,%rcx,8), %xmm0
    movsd %xmm0, 416(%rbp,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jb commonloop
    jmp visc_check

zero_flux:
    xorpd %xmm0, %xmm0
    xor %ecx, %ecx
zloop:
    movsd %xmm0, 416(%rbp,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jb zloop
    # fall through

visc_check:
    movsd 24(%rbp), %xmm0       # cvisc
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je store_out                # cvisc == 0
    # cell A = cell f-1 = q + 56*(f+2)
    imul $56, %r10, %rax
    lea 112(%r12,%rax), %rax
    movsd 8(%rax), %xmm2        # u_A
    subsd 64(%rax), %xmm2       # - u_B (cell f = A+56)
    maxsd %xmm1, %xmm2          # max(u_A - u_B, 0)
    mulsd %xmm0, %xmm2          # nu = cvisc*max(...)
    movsd %xmm2, 656(%rbp)
    mov %rax, %rsi
    lea 576(%rbp), %r8
    xor %r9d, %r9d
cloop:
    movsd 0(%rsi), %xmm0        # rho
    movsd 8(%rsi), %xmm1        # u
    movsd 16(%rsi), %xmm2       # v
    movsd 24(%rsi), %xmm3       # w
    movsd 48(%rsi), %xmm4       # re
    movsd %xmm0, 0(%r8)
    movapd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 8(%r8)
    movapd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%r8)
    movapd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%r8)
    movapd %xmm1, %xmm5
    mulsd %xmm1, %xmm5          # u^2
    movapd %xmm2, %xmm6
    mulsd %xmm2, %xmm6          # v^2
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd %xmm3, %xmm6          # w^2
    addsd %xmm6, %xmm5
    movsd C_05(%rip), %xmm6
    mulsd %xmm0, %xmm6          # 0.5*rho
    mulsd %xmm5, %xmm6          # *sum
    addsd %xmm4, %xmm6          # + re
    movsd %xmm6, 32(%r8)
    add $56, %rsi
    add $40, %r8
    inc %r9
    cmp $2, %r9
    jb cloop
    # F += nu*(C_A - C_B)
    xor %ecx, %ecx
vloop:
    movsd 576(%rbp,%rcx,8), %xmm0
    subsd 616(%rbp,%rcx,8), %xmm0
    mulsd 656(%rbp), %xmm0
    addsd 416(%rbp,%rcx,8), %xmm0
    movsd %xmm0, 416(%rbp,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jb vloop

store_out:
    imul $40, %r10, %rdi        # 5*f doubles
    add %r14, %rdi
    xor %ecx, %ecx
sloop:
    movsd 416(%rbp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    inc %rcx
    cmp $5, %rcx
    jb sloop

face_next:
    add $128, %rdx
    inc %r10
    cmp %r15, %r10
    jle face_loop

# ---------------------------------------------------------------
# epilogue
# ---------------------------------------------------------------
done:
    lea 1024(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

# ---------------------------------------------------------------
# constants
# ---------------------------------------------------------------
    .section .rodata
    .p2align 4
ABSMASK:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
C_ONE:
    .double 1.0
C_05:
    .double 0.5
C_010:
    .double 0.10
C_085:
    .double 0.85
C_075:
    .double 0.75
C_TINY99:
    .double 1e-99
C_1E36:
    .double 1e-36
C_D1312:
    .double 1.0833333333333333
C_D025:
    .double 0.25
C_D01:
    .double 0.1
C_D03:
    .double 0.3
C_D06:
    .double 0.6
C_3:
    .double 3.0
C_4:
    .double 4.0
C_5:
    .double 5.0
C_6:
    .double 6.0
C_7:
    .double 7.0
C_11:
    .double 11.0

    .section .note.GNU-stack,"",@progbits
