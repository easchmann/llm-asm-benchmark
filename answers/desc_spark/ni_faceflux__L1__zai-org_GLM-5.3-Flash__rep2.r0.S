# ni_faceflux — WENO5 + HLLC/HLL Riemann flux with flattening and artificial viscosity
# GNU assembler (AT&T), x86-64 System V, no external calls, SSE2 only.

    .text
    .globl  ni_faceflux
    .type   ni_faceflux, @function
    .p2align 4
ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $88, %rsp

    # ---- save arguments ----
    mov     %rdi, -64(%rbp)          # n
    mov     %rcx, -72(%rbp)          # hybrid
    mov     %rsi, %r12               # q
    mov     %rdx, %r14               # shock
    mov     16(%rbp), %r13           # flux (7th integer arg, on stack)
    movsd   %xmm0, -80(%rbp)         # tiny
    movsd   %xmm1, -88(%rbp)         # smalldens
    movsd   %xmm2, -96(%rbp)         # smallpres
    movsd   %xmm3, -104(%rbp)        # cvisc

    # ---- allocate buffers: scratch(256B) | flat(8(n+2)) | left(56(n+2)) | right(56(n+2)) ----
    mov     %rdi, %rax
    add     $2, %rax
    imul    $120, %rax, %rax
    add     $256, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, -136(%rbp)         # scratch base
    lea     256(%rsp), %rax
    mov     %rax, -112(%rbp)         # flat
    mov     %rdi, %rcx
    add     $2, %rcx
    shl     $3, %rcx                 # 8*(n+2)
    add     %rcx, %rax
    mov     %rax, -120(%rbp)         # left
    imul    $7, %rcx, %rcx           # 56*(n+2)
    add     %rcx, %rax
    mov     %rax, -128(%rbp)         # right

    mov     -64(%rbp), %r15
    inc     %r15                     # bound = n+1

# =================================================================
# Step 1: flattening coefficient flat[i], i = 0..n+1  (cell c = i-1)
# =================================================================
    mov     -112(%rbp), %r8          # flat
    xor     %r11, %r11               # 56*i
.La_loop:
    # d1 = |p[c+1] - p[c-1]|
    movsd   200(%r12,%r11), %xmm0
    movsd   88(%r12,%r11), %xmm1
    subsd   %xmm1, %xmm0
    andpd   m_abs(%rip), %xmm0       # d1
    movaps  %xmm0, %xmm9             # save d1
    # d2 = |p[c+2] - p[c-2]|
    movsd   256(%r12,%r11), %xmm1
    movsd   32(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    andpd   m_abs(%rip), %xmm1       # d2
    maxsd   ceps99(%rip), %xmm1
    divsd   %xmm1, %xmm0             # b = d1 / max(d2,1e-99)
    movsd   c085(%rip), %xmm3
    subsd   %xmm0, %xmm3
    divsd   c010(%rip), %xmm3
    minsd   cone(%rip), %xmm3
    maxsd   czero(%rip), %xmm3       # a
    # z = d1 / (gamma[c]*p[c])
    movsd   152(%r12,%r11), %xmm4    # gamma[c]
    movsd   144(%r12,%r11), %xmm5    # p[c]
    mulsd   %xmm5, %xmm4
    movaps  %xmm9, %xmm0
    divsd   %xmm4, %xmm0             # z
    movsd   cone(%rip), %xmm6        # g = 1
    movsd   176(%r12,%r11), %xmm7    # u[c+1]
    movsd   120(%r12,%r11), %xmm8    # u[c]
    comisd  %xmm8, %xmm7
    jae     .La_no
    movsd   c075(%rip), %xmm9
    subsd   %xmm0, %xmm9
    divsd   c05(%rip), %xmm9
    minsd   cone(%rip), %xmm9
    maxsd   %xmm3, %xmm9
    movaps  %xmm9, %xmm6
.La_no:
    minsd   cone(%rip), %xmm6
    movsd   %xmm6, (%r8,%rcx,8)      # flat[i]
    add     $56, %r11
    inc     %rcx
    cmp     %r15, %rcx
    jle     .La_loop

# =================================================================
# Step 2: WENO face states, i = 0..n+1, j = 0..6
#   r10 = q + 56*i ; r9 = left + 56*i ; r8 = right + 56*i
#   rdx = 8*j ; rdi = flat ; rbx = scratch
# =================================================================
    mov     %r12, %r10
    mov     -120(%rbp), %r9
    mov     -128(%rbp), %r8
    mov     -136(%rbp), %rbx
    mov     -112(%rbp), %rdi
    xor     %r11, %r11
.Lb_loop:
    xor     %rdx, %rdx
.Lb_inner:
    movsd   (%r10,%rdx), %xmm0       # s0 (cell c-2)
    movsd   56(%r10,%rdx), %xmm1     # s1 (c-1)
    movsd   112(%r10,%rdx), %xmm2    # s2 (c)
    movsd   168(%r10,%rdx), %xmm3    # s3 (c+1)
    movsd   224(%r10,%rdx), %xmm4    # s4 (c+2)
    # R1 = (2 s0 - 7 s1 + 11 s2)/6
    movsd   c2(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   c7(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   c11(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, (%rbx)
    # R2 = (-s1 + 5 s2 + 2 s3)/6
    movsd   c5(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movaps  %xmm1, %xmm6
    xorpd   m_neg(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   c2(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 8(%rbx)
    # R3 = (2 s2 + 5 s3 - s4)/6
    movsd   c2(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   c5(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 16(%rbx)
    # L1 = (-s0 + 5 s1 + 2 s2)/6
    movsd   c5(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movaps  %xmm0, %xmm6
    xorpd   m_neg(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   c2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 24(%rbx)
    # L2 = (2 s1 + 5 s2 - s3)/6
    movsd   c2(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   c5(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 32(%rbx)
    # L3 = (11 s2 - 7 s3 + 2 s4)/6
    movsd   c11(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   c7(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   c2(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    divsd   c6(%rip), %xmm5
    movsd   %xmm5, 40(%rbx)
    # b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2
    movsd   c2(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movaps  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   c1312(%rip), %xmm5
    mulsd   %xmm6, %xmm5
    movsd   c4(%rip), %xmm8
    mulsd   %xmm1, %xmm8
    movaps  %xmm0, %xmm6
    subsd   %xmm8, %xmm6
    movsd   c3(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm6
    mulsd   %xmm6, %xmm6
    movsd   c025(%rip), %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm5
    movaps  %xmm5, %xmm11            # b1
    # b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2
    movsd   c2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movaps  %xmm1, %xmm5
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c1312(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movaps  %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c025(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm6
    movaps  %xmm6, %xmm12            # b2
    # b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2
    movsd   c2(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    movaps  %xmm2, %xmm5
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c1312(%rip), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   c3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   c4(%rip), %xmm8
    mulsd   %xmm3, %xmm8
    subsd   %xmm8, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   c025(%rip), %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm6
    movaps  %xmm6, %xmm13            # b3
    # tau = |b1 - b3| ; ck = 1 + tau/(bk + 1e-36)
    movaps  %xmm11, %xmm5
    subsd   %xmm13, %xmm5
    andpd   m_abs(%rip), %xmm5       # tau
    movaps  %xmm11, %xmm6
    addsd   ceps36(%rip), %xmm6
    movaps  %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   cone(%rip), %xmm7        # c1
    movaps  %xmm12, %xmm6
    addsd   ceps36(%rip), %xmm6
    movaps  %xmm5, %xmm8
    divsd   %xmm6, %xmm8
    addsd   cone(%rip), %xmm8        # c2
    movaps  %xmm13, %xmm6
    addsd   ceps36(%rip), %xmm6
    movaps  %xmm5, %xmm9
    divsd   %xmm6, %xmm9
    addsd   cone(%rip), %xmm9        # c3
    # right weights (0.1, 0.6, 0.3)*ck, normalized -> r
    movsd   c01(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    movsd   c06(%rip), %xmm14
    mulsd   %xmm8, %xmm14
    movsd   c03(%rip), %xmm15
    mulsd   %xmm9, %xmm15
    movaps  %xmm10, %xmm5
    addsd   %xmm14, %xmm5
    addsd   %xmm15, %xmm5
    divsd   %xmm5, %xmm10
    divsd   %xmm5, %xmm14
    divsd   %xmm5, %xmm15
    movsd   (%rbx), %xmm0            # R1
    mulsd   %xmm10, %xmm0
    movsd   8(%rbx), %xmm1           # R2
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%rbx), %xmm1          # R3
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0             # r
    # left weights (0.3, 0.6, 0.1)*ck, normalized -> l
    movsd   c03(%rip), %xmm10
    mulsd   %xmm7, %xmm10
    movsd   c06(%rip), %xmm14
    mulsd   %xmm8, %xmm14
    movsd   c01(%rip), %xmm15
    mulsd   %xmm9, %xmm15
    movaps  %xmm10, %xmm5
    addsd   %xmm14, %xmm5
    addsd   %xmm15, %xmm5
    divsd   %xmm5, %xmm10
    divsd   %xmm5, %xmm14
    divsd   %xmm5, %xmm15
    movsd   24(%rbx), %xmm1          # L1
    mulsd   %xmm10, %xmm1
    movsd   32(%rbx), %xmm4          # L2
    mulsd   %xmm14, %xmm4
    addsd   %xmm4, %xmm1
    movsd   40(%rbx), %xmm4          # L3
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm1             # l
    # flattening blend with s2
    movsd   (%rdi,%rcx,8), %xmm3     # flat[i]
    movsd   cone(%rip), %xmm5
    subsd   %xmm3, %xmm5             # 1 - f
    movaps  %xmm5, %xmm4
    mulsd   %xmm2, %xmm4             # (1-f)*s2
    mulsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0             # r
    mulsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1             # l
    # TVD limiter: if (r-s2)*(s2-l) <= 0 -> l = r = s2
    movaps  %xmm0, %xmm5
    subsd   %xmm2, %xmm5
    movaps  %xmm2, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   %xmm6, %xmm5
    comisd  czero(%rip), %xmm5
    ja      .Lb_keep
    movaps  %xmm2, %xmm0
    movaps  %xmm2, %xmm1
.Lb_keep:
    movsd   %xmm1, (%r9,%rdx)        # left[i][j] = l
    movsd   %xmm0, (%r8,%rdx)        # right[i][j] = r
    add     $8, %rdx
    cmp     $56, %rdx
    jb      .Lb_inner
    # clamp rho (j=0) and p (j=4) on both states
    movsd   (%r9), %xmm0
    maxsd   -88(%rbp), %xmm0
    movsd   %xmm0, (%r9)
    movsd   32(%r9), %xmm0
    maxsd   -96(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    movsd   (%r8), %xmm0
    maxsd   -88(%rbp), %xmm0
    movsd   %xmm0, (%r8)
    movsd   32(%r8), %xmm0
    maxsd   -96(%rbp), %xmm0
    movsd   %xmm0, 32(%r8)
    add     $56, %r10
    add     $56, %r9
    add     $56, %r8
    inc     %rcx
    cmp     %r15, %rcx
    jle     .Lb_loop

# =================================================================
# Step 3 + 4: face loop, f = 0..n
#   r15 = right ; rbx = scratch ; rcx = f ; r11 = 56*f ; r9 = 40*f
# =================================================================
    mov     -128(%rbp), %r15
    mov     -136(%rbp), %rbx
    xor     %rcx, %rcx
    xor     %r11, %r11
    xor     %r9, %r9
.Lc_loop:
    cmp     -64(%rbp), %rcx
    jg      .Lc_done
    mov     -120(%rbp), %rsi         # left
    # L = right[f-1]
    movsd   (%r15,%r11), %xmm0       # rhoL
    movsd   8(%r15,%r11), %xmm1      # uL
    movsd   16(%r15,%r11), %xmm2     # vL
    movsd   24(%r15,%r11), %xmm3     # wL
    movsd   32(%r15,%r11), %xmm4     # pL
    movsd   40(%r15,%r11), %xmm5     # gL
    movsd   48(%r15,%r11), %xmm13    # reL
    # R = left[f]
    movsd   (%rsi,%r11), %xmm6       # rhoR
    movsd   8(%rsi,%r11), %xmm7      # uR
    movsd   16(%rsi,%r11), %xmm8     # vR
    movsd   24(%rsi,%r11), %xmm9     # wR
    movsd   32(%rsi,%r11), %xmm10    # pR
    movsd   40(%rsi,%r11), %xmm11    # gR
    movsd   48(%rsi,%r11), %xmm14    # reR
    # zero flux if min(rhoL,rhoR,pL,pR) < tiny
    movaps  %xmm0, %xmm12
    minsd   %xmm6, %xmm12
    minsd   %xmm4, %xmm12
    minsd   %xmm10, %xmm12
    comisd  -80(%rbp), %xmm12
    jb      .Lc_zero
    # U_L -> scratch
    movsd   %xmm0, (%rbx)            # U0
    movsd   %xmm0, 200(%rbx)         # spill rhoL
    movaps  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, 8(%rbx)          # U1 = rhoL*uL
    movaps  %xmm0, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 16(%rbx)         # U2
    movaps  %xmm0, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, 24(%rbx)         # U3
    movaps  %xmm1, %xmm15
    mulsd   %xmm1, %xmm15            # uL^2
    movaps  %xmm2, %xmm12
    mulsd   %xmm2, %xmm12            # vL^2
    addsd   %xmm12, %xmm15
    movaps  %xmm3, %xmm12
    mulsd   %xmm3, %xmm12            # wL^2
    addsd   %xmm12, %xmm15
    mulsd   c05(%rip), %xmm15
    mulsd   %xmm0, %xmm15
    addsd   %xmm13, %xmm15
    movsd   %xmm15, 32(%rbx)         # U4
    movsd   %xmm1, 184(%rbx)         # spill uL
    movsd   %xmm4, 168(%rbx)         # spill pL
    # U_R -> scratch
    movsd   %xmm6, 40(%rbx)          # U0
    movsd   %xmm6, 208(%rbx)         # spill rhoR
    movaps  %xmm6, %xmm15
    mulsd   %xmm7, %xmm15
    movsd   %xmm15, 48(%rbx)         # U1
    movaps  %xmm6, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm15, 56(%rbx)         # U2
    movaps  %xmm6, %xmm15
    mulsd   %xmm9, %xmm15
    movsd   %xmm15, 64(%rbx)         # U3
    movaps  %xmm7, %xmm15
    mulsd   %xmm7, %xmm15
    movaps  %xmm8, %xmm12
    mulsd   %xmm8, %xmm12
    addsd   %xmm12, %xmm15
    movaps  %xmm9, %xmm12
    mulsd   %xmm9, %xmm12
    addsd   %xmm12, %xmm15
    mulsd   c05(%rip), %xmm15
    mulsd   %xmm6, %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 72(%rbx)         # U4
    movsd   %xmm7, 192(%rbx)         # spill uR
    movsd   %xmm10, 176(%rbx)        # spill pR
    # sound speeds
    movaps  %xmm5, %xmm1
    mulsd   %xmm4, %xmm1
    divsd   %xmm0, %xmm1
    sqrtsd  %xmm1, %xmm1             # cL
    movaps  %xmm11, %xmm2
    mulsd   %xmm10, %xmm2
    divsd   %xmm6, %xmm2
    sqrtsd  %xmm2, %xmm2             # cR
    # SL = min(uL-cL, uR-cR) ; SR = max(uL+cL, uR+cR)
    movaps  %xmm1, %xmm3
    movsd   184(%rbx), %xmm1         # uL
    movaps  %xmm1, %xmm12
    subsd   %xmm3, %xmm12            # uL - cL
    movaps  %xmm7, %xmm13
    subsd   %xmm2, %xmm13            # uR - cR
    minsd   %xmm13, %xmm12
    movaps  %xmm12, %xmm4            # SL
    movaps  %xmm1, %xmm13
    addsd   %xmm3, %xmm13            # uL + cL
    movaps  %xmm7, %xmm14
    addsd   %xmm2, %xmm14            # uR + cR
    maxsd   %xmm14, %xmm13
    movaps  %xmm13, %xmm5            # SR
    # F_L -> scratch (f0 = U1, f1 = U1*uL + pL, f2..f3 = U*u, f4 = (U4+pL)*uL)
    movsd   8(%rbx), %xmm0
    movsd   %xmm0, 80(%rbx)
    movsd   8(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    addsd   168(%rbx), %xmm0
    movsd   %xmm0, 88(%rbx)
    movsd   16(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    movsd   %xmm0, 96(%rbx)
    movsd   24(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    movsd   %xmm0, 104(%rbx)
    movsd   32(%rbx), %xmm0
    addsd   168(%rbx), %xmm0
    mulsd   184(%rbx), %xmm0
    movsd   %xmm0, 112(%rbx)
    # F_R -> scratch
    movsd   48(%rbx), %xmm0
    movsd   %xmm0, 120(%rbx)
    movsd   48(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    addsd   176(%rbx), %xmm0
    movsd   %xmm0, 128(%rbx)
    movsd   56(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    movsd   %xmm0, 136(%rbx)
    movsd   64(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    movsd   %xmm0, 144(%rbx)
    movsd   72(%rbx), %xmm0
    addsd   176(%rbx), %xmm0
    mulsd   192(%rbx), %xmm0
    movsd   %xmm0, 152(%rbx)
    # branch: hybrid HLL / simple upwind / HLLC
    mov     -72(%rbp), %rax
    test    %rax, %rax
    jz      .Lc_slcheck
    mov     (%r14,%rcx,8), %rax      # shock[f]   (= shock of cell f-1)
    or      8(%r14,%rcx,8), %rax     # shock[f+1] (= shock of cell f)
    jnz     .Lc_hll
.Lc_slcheck:
    comisd  czero(%rip), %xmm4
    jae     .Lc_outfl                # SL >= 0 -> F_L
    comisd  czero(%rip), %xmm5
    jb      .Lc_outfr                # SR < 0  -> F_R
    # ---------------- HLLC ----------------
.Lc_hllc:
    movsd   200(%rbx), %xmm0         # rhoL
    movaps  %xmm4, %xmm6
    subsd   184(%rbx), %xmm6
    mulsd   %xmm0, %xmm6             # lm
    movsd   208(%rbx), %xmm7         # rhoR
    movaps  %xmm5, %xmm8
    subsd   192(%rbx), %xmm8
    mulsd   %xmm7, %xmm8             # rm
    movaps  %xmm8, %xmm9
    mulsd   192(%rbx), %xmm9         # rm*uR
    movaps  %xmm6, %xmm10
    mulsd   184(%rbx), %xmm10        # lm*uL
    subsd   %xmm10, %xmm9
    movsd   168(%rbx), %xmm10
    subsd   176(%rbx), %xmm10        # pL - pR
    addsd   %xmm10, %xmm9
    movaps  %xmm8, %xmm10
    subsd   %xmm6, %xmm10            # rm - lm
    divsd   %xmm10, %xmm9            # qs
    movaps  %xmm9, %xmm10
    subsd   184(%rbx), %xmm10
    mulsd   %xmm6, %xmm10
    addsd   168(%rbx), %xmm10        # ps
    comisd  czero(%rip), %xmm9
    jb      .Lc_selR
    movaps  %xmm4, %xmm11            # S = SL
    lea     (%rbx), %r8              # U_K = U_L
    lea     80(%rbx), %rdx           # F_K = F_L
    movsd   200(%rbx), %xmm0         # rhoK
    movsd   184(%rbx), %xmm1         # uK
    movsd   168(%rbx), %xmm2         # pK
    jmp     .Lc_hllc2
.Lc_selR:
    movaps  %xmm5, %xmm11            # S = SR
    lea     40(%rbx), %r8            # U_K = U_R
    lea     120(%rbx), %rdx          # F_K = F_R
    movsd   208(%rbx), %xmm0
    movsd   192(%rbx), %xmm1
    movsd   176(%rbx), %xmm2
.Lc_hllc2:
    movaps  %xmm11, %xmm3
    subsd   %xmm1, %xmm3             # nk = S - uK
    movaps  %xmm11, %xmm15
    subsd   %xmm9, %xmm15            # dk = S - qs
    movaps  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6
    divsd   %xmm15, %xmm6            # Us0 = rhoK*nk/dk
    movaps  %xmm6, %xmm7
    mulsd   %xmm9, %xmm7             # Us1 = Us0*qs
    movsd   16(%r8), %xmm12
    mulsd   %xmm3, %xmm12
    divsd   %xmm15, %xmm12           # Us2
    movsd   24(%r8), %xmm13
    mulsd   %xmm3, %xmm13
    divsd   %xmm15, %xmm13           # Us3
    movsd   32(%r8), %xmm14
    mulsd   %xmm3, %xmm14            # U4*nk
    movaps  %xmm10, %xmm8            # ps
    mulsd   %xmm9, %xmm8             # ps*qs
    addsd   %xmm8, %xmm14
    movaps  %xmm2, %xmm8
    mulsd   %xmm1, %xmm8             # pK*uK
    subsd   %xmm8, %xmm14
    divsd   %xmm15, %xmm14           # Us4
    movsd   %xmm6, 216(%rbx)
    movsd   %xmm7, 224(%rbx)
    movsd   %xmm12, 232(%rbx)
    movsd   %xmm13, 240(%rbx)
    movsd   %xmm14, 248(%rbx)
    movsd   216(%rbx), %xmm8
    subsd   (%r8), %xmm8
    mulsd   %xmm11, %xmm8
    addsd   (%rdx), %xmm8
    movsd   %xmm8, (%r13,%r9,1)
    movsd   224(%rbx), %xmm8
    subsd   8(%r8), %xmm8
    mulsd   %xmm11, %xmm8
    addsd   8(%rdx), %xmm8
    movsd   %xmm8, 8(%r13,%r9,1)
    subsd   16(%r8), %xmm12
    mulsd   %xmm11, %xmm12
    addsd   16(%rdx), %xmm12
    movsd   %xmm12, 16(%r13,%r9,1)
    subsd   24(%r8), %xmm13
    mulsd   %xmm11, %xmm13
    addsd   24(%rdx), %xmm13
    movsd   %xmm13, 24(%r13,%r9,1)
    subsd   32(%r8), %xmm14
    mulsd   %xmm11, %xmm14
    addsd   32(%rdx), %xmm14
    movsd   %xmm14, 32(%r13,%r9,1)
    jmp     .Lc_visc
    # ---------------- HLL (hybrid, shock) ----------------
.Lc_hll:
    movaps  %xmm5, %xmm15
    mulsd   %xmm4, %xmm15            # SR*SL
    movaps  %xmm5, %xmm14
    subsd   %xmm4, %xmm14            # SR - SL
    movsd   %xmm5, %xmm0
    mulsd   80(%rbx), %xmm0          # SR*F_L0
    movsd   %xmm4, %xmm1
    mulsd   120(%rbx), %xmm1         # SL*F_R0
    subsd   %xmm1, %xmm0
    movsd   40(%rbx), %xmm1
    subsd   (%rbx), %xmm1            # U_R0 - U_L0
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   88(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   128(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   48(%rbx), %xmm1
    subsd   8(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   96(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   136(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   56(%rbx), %xmm1
    subsd   16(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   104(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   144(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   64(%rbx), %xmm1
    subsd   24(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   %xmm5, %xmm0
    mulsd   112(%rbx), %xmm0
    movsd   %xmm4, %xmm1
    mulsd   152(%rbx), %xmm1
    subsd   %xmm1, %xmm0
    movsd   72(%rbx), %xmm1
    subsd   32(%rbx), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, 32(%r13,%r9,1)
    jmp     .Lc_visc
    # ---------------- fixed states ----------------
.Lc_outfl:
    movsd   80(%rbx), %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   88(%rbx), %xmm0
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   96(%rbx), %xmm0
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   104(%rbx), %xmm0
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   112(%rbx), %xmm0
    movsd   %xmm0, 32(%r13,%r9,1)
    jmp     .Lc_visc
.Lc_outfr:
    movsd   120(%rbx), %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   128(%rbx), %xmm0
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   136(%rbx), %xmm0
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   144(%rbx), %xmm0
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   152(%rbx), %xmm0
    movsd   %xmm0, 32(%r13,%r9,1)
    jmp     .Lc_visc
.Lc_zero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r13,%r9,1)
    movsd   %xmm0, 8(%r13,%r9,1)
    movsd   %xmm0, 16(%r13,%r9,1)
    movsd   %xmm0, 24(%r13,%r9,1)
    movsd   %xmm0, 32(%r13,%r9,1)
    # ---------------- artificial viscosity ----------------
.Lc_visc:
    # nu = cvisc * max(uA - uB, 0)
    movsd   120(%r12,%r11), %xmm0    # uA
    subsd   176(%r12,%r11), %xmm0    # uA - uB
    maxsd   czero(%rip), %xmm0
    mulsd   -104(%rbp), %xmm0        # nu
    # component 0: rho
    movsd   112(%r12,%r11), %xmm1
    subsd   168(%r12,%r11), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13,%r9,1), %xmm1
    movsd   %xmm1, (%r13,%r9,1)
    # component 1: rho*u
    movsd   112(%r12,%r11), %xmm1
    mulsd   120(%r12,%r11), %xmm1
    movsd   168(%r12,%r11), %xmm2
    mulsd   176(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%r13,%r9,1), %xmm1
    movsd   %xmm1, 8(%r13,%r9,1)
    # component 2: rho*v
    movsd   112(%r12,%r11), %xmm1
    mulsd   128(%r12,%r11), %xmm1
    movsd   168(%r12,%r11), %xmm2
    mulsd   184(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%r13,%r9,1), %xmm1
    movsd   %xmm1, 16(%r13,%r9,1)
    # component 3: rho*w
    movsd   112(%r12,%r11), %xmm1
    mulsd   136(%r12,%r11), %xmm1
    movsd   168(%r12,%r11), %xmm2
    mulsd   192(%r12,%r11), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%r13,%r9,1), %xmm1
    movsd   %xmm1, 24(%r13,%r9,1)
    # component 4: energy
    movsd   120(%r12,%r11), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   128(%r12,%r11), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   136(%r12,%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   c05(%rip), %xmm1
    movsd   112(%r12,%r11), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   160(%r12,%r11), %xmm4    # EA
    movsd   176(%r12,%r11), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   184(%r12,%r11), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   192(%r12,%r11), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   c05(%rip), %xmm5
    movsd   168(%r12,%r11), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   216(%r12,%r11), %xmm6    # EB
    subsd   %xmm6, %xmm4
    mulsd   %xmm0, %xmm4
    addsd   32(%r13,%r9,1), %xmm4
    movsd   %xmm4, 32(%r13,%r9,1)
    add     $56, %r11
    add     $40, %r9
    inc     %rcx
    jmp     .Lc_loop

.Lc_done:
    lea     -48(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# =================================================================
.section .rodata
    .align 16
m_abs:   .quad 0x7FFFFFFFFFFFFFFF
         .quad 0x7FFFFFFFFFFFFFFF
m_neg:   .quad 0x8000000000000000
         .quad 0x8000000000000000
c01:     .double 0.1
c03:     .double 0.3
c025:    .double 0.25
c05:     .double 0.5
c06:     .double 0.6
c2:      .double 2.0
c3:      .double 3.0
c4:      .double 4.0
c5:      .double 5.0
c6:      .double 6.0
c7:      .double 7.0
c11:     .double 11.0
cone:    .double 1.0
czero:   .double 0.0
c085:    .double 0.85
c010:    .double 0.10
c075:    .double 0.75
c1312:   .double 1.0833333333333333
ceps36:  .double 1e-36
ceps99:  .double 1e-99
