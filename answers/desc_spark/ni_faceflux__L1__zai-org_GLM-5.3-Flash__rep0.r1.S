# ni_faceflux -- WENO5 reconstruction + hybrid HLLC Riemann solver + AV
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# GNU as, AT&T syntax, x86-64 System V.  Leaf function (no calls).

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $288, %rsp              # locals at rbp-48 .. rbp-328

        # ---- spill arguments -----------------------------------------
        movsd   %xmm0, -48(%rbp)        # tiny
        movsd   %xmm1, -56(%rbp)        # smalldens
        movsd   %xmm2, -64(%rbp)        # smallpres
        movsd   %xmm3, -72(%rbp)        # cvisc
        movq    %rcx, -80(%rbp)         # hybrid
        mov     %rdi, %r14              # n
        mov     %r8,  %rbx              # flux
        mov     %rdx, %r15              # shock
        # %rsi = q  (kept throughout)

        # ---- work space: flat[(n+2)], left[(n+2)][7], right[(n+2)][7]
        lea     2(%r14), %rax
        imul    $120, %rax, %rax
        add     $15, %rax
        and     $-16, %rax
        sub     %rax, %rsp
        mov     %rsp, %r13              # buffer base == flat base

# ============================ STEP 1: flattening ==========================
# f_i = c+1, rax = 56*f_i ; q[7*(i+3)+v] -> byte offset 56i+168+8v
        lea     2(%r14), %rcx           # n+2 cells
        xor     %eax, %eax
        mov     %r13, %r8               # flat writer
.Lf1:
        movsd   200(%rsi,%rax), %xmm0   # p[c+1]
        subsd   88(%rsi,%rax), %xmm0    # -p[c-1]
        andpd   andmask(%rip), %xmm0    # d1
        movsd   %xmm0, %xmm3
        movsd   256(%rsi,%rax), %xmm1   # p[c+2]
        subsd   32(%rsi,%rax), %xmm1    # -p[c-2]
        andpd   andmask(%rip), %xmm1    # d2
        movsd   %xmm1, %xmm2
        maxsd   c_e99(%rip), %xmm2
        divsd   %xmm2, %xmm3            # b = d1/max(d2,1e-99)
        movsd   152(%rsi,%rax), %xmm2   # gamma[c]
        mulsd   144(%rsi,%rax), %xmm2   # gamma*p
        divsd   %xmm2, %xmm0            # z = d1/(gamma*p)
        movsd   c_085(%rip), %xmm4
        subsd   %xmm3, %xmm4
        divsd   c_010(%rip), %xmm4
        minsd   c_1(%rip), %xmm4
        maxsd   c_0(%rip), %xmm4        # a
        movsd   c_1(%rip), %xmm5        # g = 1
        movsd   176(%rsi,%rax), %xmm6   # u[c+1]
        comisd  120(%rsi,%rax), %xmm6   # u[c+1] vs u[c]
        jae     .Lf1s
        movsd   c_075(%rip), %xmm6
        subsd   %xmm0, %xmm6
        divsd   c_050(%rip), %xmm6
        minsd   c_1(%rip), %xmm6
        maxsd   %xmm4, %xmm6            # max(a, min(1,(0.75-z)/0.5))
        movsd   %xmm6, %xmm5
.Lf1s:
        minsd   c_1(%rip), %xmm5
        movsd   %xmm5, (%r8)            # flat[f_i]
        add     $56, %rax
        add     $8, %r8
        dec     %rcx
        jnz     .Lf1

# ===================== STEP 2: WENO face states ===========================
        lea     2(%r14), %rcx           # m = n+2
        mov     %r13, %r8               # flat reader (flat + 8 f_i)
        mov     %rcx, %r12
        shl     $3, %r12
        add     %r13, %r12              # left base
        mov     %rcx, %r9
        imul    $56, %r9, %r9
        add     %r12, %r9               # right base
        mov     %rsi, %r10              # q + 56 f_i  (s0 base)
.Lf2o:
        xor     %eax, %eax              # 8*k
        mov     $7, %edx
.Lf2i:
        movsd   (%r10,%rax), %xmm0      # s0
        movsd   56(%r10,%rax), %xmm1    # s1
        movsd   112(%r10,%rax), %xmm2   # s2
        movsd   168(%r10,%rax), %xmm3   # s3
        movsd   224(%r10,%rax), %xmm4   # s4
        # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
        movsd   %xmm1, %xmm8
        addsd   %xmm1, %xmm8            # 2s1
        movsd   %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5            # t1
        movsd   %xmm1, %xmm9
        mulsd   c_4(%rip), %xmm9
        movsd   %xmm0, %xmm8
        subsd   %xmm9, %xmm8
        movsd   %xmm2, %xmm9
        mulsd   c_3(%rip), %xmm9
        addsd   %xmm9, %xmm8            # t2
        mulsd   %xmm5, %xmm5
        mulsd   c_1312(%rip), %xmm5
        mulsd   %xmm8, %xmm8
        mulsd   c_q(%rip), %xmm8
        addsd   %xmm8, %xmm5            # b1
        # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
        movsd   %xmm2, %xmm8
        addsd   %xmm2, %xmm8
        movsd   %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        movsd   %xmm1, %xmm8
        subsd   %xmm3, %xmm8
        mulsd   %xmm6, %xmm6
        mulsd   c_1312(%rip), %xmm6
        mulsd   %xmm8, %xmm8
        mulsd   c_q(%rip), %xmm8
        addsd   %xmm8, %xmm6            # b2
        # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
        movsd   %xmm3, %xmm8
        addsd   %xmm3, %xmm8
        movsd   %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   c_3(%rip), %xmm8
        movsd   %xmm3, %xmm9
        mulsd   c_4(%rip), %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm7, %xmm7
        mulsd   c_1312(%rip), %xmm7
        mulsd   %xmm8, %xmm8
        mulsd   c_q(%rip), %xmm8
        addsd   %xmm8, %xmm7            # b3
        # tau and c1..c3
        movsd   %xmm5, %xmm12
        subsd   %xmm7, %xmm12
        andpd   andmask(%rip), %xmm12   # tau
        addsd   c_e36(%rip), %xmm5
        movsd   %xmm12, %xmm13
        divsd   %xmm5, %xmm13
        addsd   c_1(%rip), %xmm13       # c1
        addsd   c_e36(%rip), %xmm6
        movsd   %xmm12, %xmm14
        divsd   %xmm6, %xmm14
        addsd   c_1(%rip), %xmm14       # c2
        addsd   c_e36(%rip), %xmm7
        movsd   %xmm12, %xmm15
        divsd   %xmm7, %xmm15
        addsd   c_1(%rip), %xmm15       # c3
        # right reconstruction: weights (0.1,0.6,0.3) on R1,R2,R3
        movsd   %xmm13, %xmm5
        mulsd   c_p1(%rip), %xmm5
        movsd   %xmm14, %xmm6
        mulsd   c_p6(%rip), %xmm6
        movsd   %xmm15, %xmm7
        mulsd   c_p3(%rip), %xmm7
        movsd   %xmm5, %xmm12
        addsd   %xmm6, %xmm12
        addsd   %xmm7, %xmm12           # sum wr
        movsd   %xmm0, %xmm9            # R1 = (2s0-7s1+11s2)/6
        mulsd   c_2(%rip), %xmm9
        movsd   %xmm1, %xmm10
        mulsd   c_n7(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm2, %xmm10
        mulsd   c_11(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        mulsd   %xmm5, %xmm9
        movsd   %xmm9, %xmm8
        movsd   %xmm1, %xmm9            # R2 = (-s1+5s2+2s3)/6
        mulsd   c_n1(%rip), %xmm9
        movsd   %xmm2, %xmm10
        mulsd   c_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   c_2(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm8
        movsd   %xmm2, %xmm9            # R3 = (2s2+5s3-s4)/6
        mulsd   c_2(%rip), %xmm9
        movsd   %xmm3, %xmm10
        mulsd   c_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm4, %xmm10
        mulsd   c_n1(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm8
        divsd   %xmm12, %xmm8           # r
        # left reconstruction: weights (0.3,0.6,0.1) on L1,L2,L3
        movsd   %xmm13, %xmm5
        mulsd   c_p3(%rip), %xmm5
        movsd   %xmm14, %xmm6
        mulsd   c_p6(%rip), %xmm6
        movsd   %xmm15, %xmm7
        mulsd   c_p1(%rip), %xmm7
        movsd   %xmm5, %xmm12
        addsd   %xmm6, %xmm12
        addsd   %xmm7, %xmm12           # sum wl
        movsd   %xmm0, %xmm9            # L1 = (-s0+5s1+2s2)/6
        mulsd   c_n1(%rip), %xmm9
        movsd   %xmm1, %xmm10
        mulsd   c_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm2, %xmm10
        mulsd   c_2(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        mulsd   %xmm5, %xmm9
        movsd   %xmm9, %xmm11
        movsd   %xmm1, %xmm9            # L2 = (2s1+5s2-s3)/6
        mulsd   c_2(%rip), %xmm9
        movsd   %xmm2, %xmm10
        mulsd   c_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   c_n1(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        mulsd   %xmm6, %xmm9
        addsd   %xmm9, %xmm11
        movsd   %xmm2, %xmm9            # L3 = (11s2-7s3+2s4)/6
        mulsd   c_11(%rip), %xmm9
        movsd   %xmm3, %xmm10
        mulsd   c_n7(%rip), %xmm10
        addsd   %xmm10, %xmm9
        movsd   %xmm4, %xmm10
        mulsd   c_2(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   c_6(%rip), %xmm9
        mulsd   %xmm7, %xmm9
        addsd   %xmm9, %xmm11
        divsd   %xmm12, %xmm11          # l
        # flattening blend
        movsd   (%r8), %xmm12           # flat[c]
        movsd   c_1(%rip), %xmm13
        subsd   %xmm12, %xmm13          # 1-flat
        mulsd   %xmm12, %xmm11
        movsd   %xmm13, %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm11          # l'
        mulsd   %xmm12, %xmm8
        movsd   %xmm13, %xmm14
        mulsd   %xmm2, %xmm14
        addsd   %xmm14, %xmm8           # r'
        # limiter: if (r-s2)*(s2-l) <= 0 then l=r=s2
        movsd   %xmm8, %xmm14
        subsd   %xmm2, %xmm14
        movsd   %xmm2, %xmm15
        subsd   %xmm11, %xmm15
        mulsd   %xmm15, %xmm14
        comisd  c_0(%rip), %xmm14
        ja      .Lf2f                   # product > 0 (ordered): keep WENO
        movsd   %xmm2, %xmm11
        movsd   %xmm2, %xmm8            # product <= 0 (or NaN): fall back
.Lf2f:
        movsd   %xmm11, (%r12,%rax)     # left[c][k]
        movsd   %xmm8, (%r9,%rax)       # right[c][k]
        add     $8, %rax
        dec     %edx
        jnz     .Lf2i
        # clamp face-state rho and p
        movsd   (%r12), %xmm0
        maxsd   -56(%rbp), %xmm0
        movsd   %xmm0, (%r12)
        movsd   32(%r12), %xmm0
        maxsd   -64(%rbp), %xmm0
        movsd   %xmm0, 32(%r12)
        movsd   (%r9), %xmm0
        maxsd   -56(%rbp), %xmm0
        movsd   %xmm0, (%r9)
        movsd   32(%r9), %xmm0
        maxsd   -64(%rbp), %xmm0
        movsd   %xmm0, 32(%r9)
        add     $56, %r10
        add     $56, %r12
        add     $56, %r9
        add     $8, %r8
        dec     %rcx
        jnz     .Lf2o

# ==================== STEP 3/4: Riemann flux per face =====================
        mov     %r12, %r10              # r12 ended at right base -> L ptr
        mov     %r14, %rax
        imul    $56, %rax, %rax
        add     $112, %rax              # LB = 56n+112
        mov     %r10, %r8
        sub     %rax, %r8               # left base
        add     $56, %r8                # R ptr = left[cell f] = leftbase+56f+56
        xor     %r9d, %r9d              # 8*f
        mov     %rsi, %r13
        add     $112, %r13              # cell f-1 base (A)
        lea     1(%r14), %rcx           # n+1 faces
.Lface:
        # ---- L face state (= right[f-1]) at %r10 ----
        movsd   (%r10), %xmm0
        movsd   %xmm0, -96(%rbp)        # rhoL
        movsd   8(%r10), %xmm0
        movsd   %xmm0, -104(%rbp)       # uL
        movsd   16(%r10), %xmm0
        movsd   %xmm0, -112(%rbp)       # vL
        movsd   24(%r10), %xmm0
        movsd   %xmm0, -120(%rbp)       # wL
        movsd   32(%r10), %xmm0
        movsd   %xmm0, -128(%rbp)       # pL
        movsd   40(%r10), %xmm5         # gammaL
        movsd   %xmm5, %xmm6
        mulsd   -128(%rbp), %xmm6
        divsd   -96(%rbp), %xmm6
        sqrtsd  %xmm6, %xmm6
        movsd   %xmm6, -320(%rbp)       # cL
        movsd   8(%r10), %xmm7          # EL = .5 rho (u^2+v^2+w^2)+re
        mulsd   %xmm7, %xmm7
        movsd   16(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm7
        movsd   24(%r10), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm7
        mulsd   c_h(%rip), %xmm7
        mulsd   -96(%rbp), %xmm7
        addsd   48(%r10), %xmm7
        movsd   %xmm7, -136(%rbp)       # EL (U4L)
        movsd   -96(%rbp), %xmm5
        mulsd   16(%r10), %xmm5
        movsd   %xmm5, -184(%rbp)       # U2L = rho v
        movsd   -96(%rbp), %xmm5
        mulsd   24(%r10), %xmm5
        movsd   %xmm5, -192(%rbp)       # U3L = rho w
        movsd   -96(%rbp), %xmm5
        mulsd   8(%r10), %xmm5
        movsd   %xmm5, -144(%rbp)       # FL0 = U1L = rho u
        movsd   -96(%rbp), %xmm5
        mulsd   8(%r10), %xmm5
        mulsd   8(%r10), %xmm5
        addsd   -128(%rbp), %xmm5
        movsd   %xmm5, -152(%rbp)       # FL1
        movsd   -96(%rbp), %xmm5
        mulsd   16(%r10), %xmm5
        mulsd   8(%r10), %xmm5
        movsd   %xmm5, -160(%rbp)       # FL2
        movsd   -96(%rbp), %xmm5
        mulsd   24(%r10), %xmm5
        mulsd   8(%r10), %xmm5
        movsd   %xmm5, -168(%rbp)       # FL3
        movsd   -136(%rbp), %xmm5
        addsd   -128(%rbp), %xmm5
        mulsd   8(%r10), %xmm5
        movsd   %xmm5, -176(%rbp)       # FL4
        # ---- R face state (= left[f]) at %r8 ----
        movsd   (%r8), %xmm0
        movsd   %xmm0, -200(%rbp)       # rhoR
        movsd   8(%r8), %xmm0
        movsd   %xmm0, -208(%rbp)       # uR
        movsd   16(%r8), %xmm0
        movsd   %xmm0, -216(%rbp)
        movsd   24(%r8), %xmm0
        movsd   %xmm0, -224(%rbp)
        movsd   32(%r8), %xmm0
        movsd   %xmm0, -232(%rbp)       # pR
        movsd   40(%r8), %xmm5
        movsd   %xmm5, %xmm6
        mulsd   -232(%rbp), %xmm6
        divsd   -200(%rbp), %xmm6
        sqrtsd  %xmm6, %xmm6            # cR
        movsd   8(%r8), %xmm7
        mulsd   %xmm7, %xmm7
        movsd   16(%r8), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm7
        movsd   24(%r8), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm7
        mulsd   c_h(%rip), %xmm7
        mulsd   -200(%rbp), %xmm7
        addsd   48(%r8), %xmm7
        movsd   %xmm7, -240(%rbp)       # ER (U4R)
        movsd   -200(%rbp), %xmm5
        mulsd   16(%r8), %xmm5
        movsd   %xmm5, -288(%rbp)       # U2R
        movsd   -200(%rbp), %xmm5
        mulsd   24(%r8), %xmm5
        movsd   %xmm5, -296(%rbp)       # U3R
        movsd   -200(%rbp), %xmm5
        mulsd   8(%r8), %xmm5
        movsd   %xmm5, -248(%rbp)       # FR0 = U1R
        movsd   -200(%rbp), %xmm5
        mulsd   8(%r8), %xmm5
        mulsd   8(%r8), %xmm5
        addsd   -232(%rbp), %xmm5
        movsd   %xmm5, -256(%rbp)       # FR1
        movsd   -200(%rbp), %xmm5
        mulsd   16(%r8), %xmm5
        mulsd   8(%r8), %xmm5
        movsd   %xmm5, -264(%rbp)       # FR2
        movsd   -200(%rbp), %xmm5
        mulsd   24(%r8), %xmm5
        mulsd   8(%r8), %xmm5
        movsd   %xmm5, -272(%rbp)       # FR3
        movsd   -240(%rbp), %xmm5
        addsd   -232(%rbp), %xmm5
        mulsd   8(%r8), %xmm5
        movsd   %xmm5, -280(%rbp)       # FR4
        # ---- SL, SR ----
        movsd   -104(%rbp), %xmm7
        subsd   -320(%rbp), %xmm7       # uL - cL
        movsd   -208(%rbp), %xmm0
        subsd   %xmm6, %xmm0            # uR - cR
        minsd   %xmm0, %xmm7
        movsd   %xmm7, -304(%rbp)       # SL
        movsd   -104(%rbp), %xmm1
        addsd   -320(%rbp), %xmm1       # uL + cL
        movsd   -208(%rbp), %xmm0
        addsd   %xmm6, %xmm0            # uR + cR
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, -312(%rbp)       # SR
        # ---- fine-structure fallback test ----
        movsd   -96(%rbp), %xmm2
        minsd   -200(%rbp), %xmm2
        minsd   -128(%rbp), %xmm2
        minsd   -232(%rbp), %xmm2
        comisd  -48(%rbp), %xmm2        # min(...) < tiny ?
        jb      .Lzero
        # ---- branch selection ----
        movsd   -304(%rbp), %xmm0       # SL
        movsd   -312(%rbp), %xmm1       # SR
        cmpq    $0, -80(%rbp)
        je      .Lnh
        cmpq    $0, (%r15,%r9)          # shock[f] (cell f-1)
        jne     .Lh
        cmpq    $0, 8(%r15,%r9)         # shock[f+1] (cell f)
        jne     .Lh
.Lnh:                                   # exact Upwind / HLLC
        comisd  c_0(%rip), %xmm0        # SL >= 0 -> F_L
        jae     .LuFL
        comisd  c_0(%rip), %xmm1        # SR < 0 -> F_R
        jb      .LuFR
        jmp     .Lmid
.Lh:                                    # hybrid switching
        comisd  c_0(%rip), %xmm0        # SL > 0 -> F_L
        ja      .LuFL
        comisd  c_0(%rip), %xmm1        # SR < 0 -> F_R
        jb      .LuFR
        # F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
        movsd   %xmm1, %xmm4
        mulsd   %xmm0, %xmm4            # SR*SL
        movsd   %xmm1, %xmm5
        subsd   %xmm0, %xmm5            # SR-SL
        movsd   -200(%rbp), %xmm2       # v0
        subsd   -96(%rbp), %xmm2
        mulsd   %xmm4, %xmm2
        movsd   %xmm1, %xmm3
        mulsd   -144(%rbp), %xmm3
        movsd   %xmm0, %xmm6
        mulsd   -248(%rbp), %xmm6
        subsd   %xmm6, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm5, %xmm3
        movsd   %xmm3, (%rbx)
        movsd   -248(%rbp), %xmm2       # v1
        subsd   -144(%rbp), %xmm2
        mulsd   %xmm4, %xmm2
        movsd   %xmm1, %xmm3
        mulsd   -152(%rbp), %xmm3
        movsd   %xmm0, %xmm6
        mulsd   -256(%rbp), %xmm6
        subsd   %xmm6, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm5, %xmm3
        movsd   %xmm3, 8(%rbx)
        movsd   -288(%rbp), %xmm2       # v2
        subsd   -184(%rbp), %xmm2
        mulsd   %xmm4, %xmm2
        movsd   %xmm1, %xmm3
        mulsd   -160(%rbp), %xmm3
        movsd   %xmm0, %xmm6
        mulsd   -264(%rbp), %xmm6
        subsd   %xmm6, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm5, %xmm3
        movsd   %xmm3, 16(%rbx)
        movsd   -296(%rbp), %xmm2       # v3
        subsd   -192(%rbp), %xmm2
        mulsd   %xmm4, %xmm2
        movsd   %xmm1, %xmm3
        mulsd   -168(%rbp), %xmm3
        movsd   %xmm0, %xmm6
        mulsd   -272(%rbp), %xmm6
        subsd   %xmm6, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm5, %xmm3
        movsd   %xmm3, 24(%rbx)
        movsd   -240(%rbp), %xmm2       # v4
        subsd   -136(%rbp), %xmm2
        mulsd   %xmm4, %xmm2
        movsd   %xmm1, %xmm3
        mulsd   -176(%rbp), %xmm3
        movsd   %xmm0, %xmm6
        mulsd   -280(%rbp), %xmm6
        subsd   %xmm6, %xmm3
        addsd   %xmm2, %xmm3
        divsd   %xmm5, %xmm3
        movsd   %xmm3, 32(%rbx)
        jmp     .Lvisc
.Lmid:                                  # HLLC middle state
        movsd   %xmm0, %xmm2
        subsd   -104(%rbp), %xmm2
        mulsd   -96(%rbp), %xmm2        # lm = rhoL*(SL-uL)
        movsd   %xmm1, %xmm3
        subsd   -208(%rbp), %xmm3
        mulsd   -200(%rbp), %xmm3       # rm = rhoR*(SR-uR)
        movsd   %xmm3, %xmm4
        mulsd   -208(%rbp), %xmm4       # rm*uR
        movsd   %xmm2, %xmm5
        mulsd   -104(%rbp), %xmm5       # lm*uL
        subsd   %xmm5, %xmm4
        addsd   -128(%rbp), %xmm4
        subsd   -232(%rbp), %xmm4
        movsd   %xmm3, %xmm5
        subsd   %xmm2, %xmm5
        divsd   %xmm5, %xmm4            # qs
        movsd   %xmm4, %xmm5
        subsd   -104(%rbp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   -128(%rbp), %xmm5       # ps
        comisd  c_0(%rip), %xmm4        # qs >= 0 -> K = L
        jae     .LmL
        jmp     .LmR
.LmL:                                   # K = L, S = SL (%xmm0)
        movsd   %xmm0, %xmm6
        subsd   -104(%rbp), %xmm6       # nk
        movsd   %xmm0, %xmm7
        subsd   %xmm4, %xmm7            # dk
        movsd   %xmm6, %xmm8
        divsd   %xmm7, %xmm8            # nk/dk
        movsd   -96(%rbp), %xmm9        # rhoK
        movsd   %xmm9, %xmm10
        mulsd   %xmm8, %xmm10           # Us0
        subsd   %xmm9, %xmm10
        mulsd   %xmm0, %xmm10
        addsd   -144(%rbp), %xmm10
        movsd   %xmm10, (%rbx)          # F0
        movsd   %xmm9, %xmm10
        mulsd   %xmm8, %xmm10
        mulsd   %xmm4, %xmm10           # Us1
        subsd   -144(%rbp), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   -152(%rbp), %xmm10
        movsd   %xmm10, 8(%rbx)         # F1
        movsd   -184(%rbp), %xmm10
        mulsd   %xmm8, %xmm10           # Us2
        subsd   -184(%rbp), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   -160(%rbp), %xmm10
        movsd   %xmm10, 16(%rbx)        # F2
        movsd   -192(%rbp), %xmm10
        mulsd   %xmm8, %xmm10           # Us3
        subsd   -192(%rbp), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   -168(%rbp), %xmm10
        movsd   %xmm10, 24(%rbx)        # F3
        movsd   -136(%rbp), %xmm10
        mulsd   %xmm6, %xmm10           # EL*nk
        movsd   %xmm5, %xmm11
        mulsd   %xmm4, %xmm11           # ps*qs
        addsd   %xmm11, %xmm10
        movsd   -128(%rbp), %xmm11
        mulsd   -104(%rbp), %xmm11      # pK*uK
        subsd   %xmm11, %xmm10
        divsd   %xmm7, %xmm10           # Us4
        subsd   -136(%rbp), %xmm10
        mulsd   %xmm0, %xmm10
        addsd   -176(%rbp), %xmm10
        movsd   %xmm10, 32(%rbx)        # F4
        jmp     .Lvisc
.LmR:                                   # K = R, S = SR
        movsd   -312(%rbp), %xmm1       # S = SR
        movsd   %xmm1, %xmm6
        subsd   -208(%rbp), %xmm6       # nk
        movsd   %xmm1, %xmm7
        subsd   %xmm4, %xmm7            # dk
        movsd   %xmm6, %xmm8
        divsd   %xmm7, %xmm8
        movsd   -200(%rbp), %xmm9       # rhoK
        movsd   %xmm9, %xmm10
        mulsd   %xmm8, %xmm10
        subsd   %xmm9, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   -248(%rbp), %xmm10
        movsd   %xmm10, (%rbx)
        movsd   %xmm9, %xmm10
        mulsd   %xmm8, %xmm10
        mulsd   %xmm4, %xmm10
        subsd   -248(%rbp), %xmm10
        mulsd   %xmm1, %xmm10
        addsd   -256(%rbp), %xmm10
        movsd   %xmm10, 8(%rbx)
        movsd   -288(%rbp), %xmm10
        mulsd   %xmm8, %xmm10
        subsd   -288(%rbp), %xmm10
        mulsd   %xmm1, %xmm10
        addsd   -264(%rbp), %xmm10
        movsd   %xmm10, 16(%rbx)
        movsd   -296(%rbp), %xmm10
        mulsd   %xmm8, %xmm10
        subsd   -296(%rbp), %xmm10
        mulsd   %xmm1, %xmm10
        addsd   -272(%rbp), %xmm10
        movsd   %xmm10, 24(%rbx)
        movsd   -240(%rbp), %xmm10
        mulsd   %xmm6, %xmm10
        movsd   %xmm5, %xmm11
        mulsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm10
        movsd   -232(%rbp), %xmm11
        mulsd   -208(%rbp), %xmm11
        subsd   %xmm11, %xmm10
        divsd   %xmm7, %xmm10
        subsd   -240(%rbp), %xmm10
        mulsd   %xmm1, %xmm10
        addsd   -280(%rbp), %xmm10
        movsd   %xmm10, 32(%rbx)
        jmp     .Lvisc
.LuFL:                                  # F = F_L
        movsd   -144(%rbp), %xmm0
        movsd   %xmm0, (%rbx)
        movsd   -152(%rbp), %xmm0
        movsd   %xmm0, 8(%rbx)
        movsd   -160(%rbp), %xmm0
        movsd   %xmm0, 16(%rbx)
        movsd   -168(%rbp), %xmm0
        movsd   %xmm0, 24(%rbx)
        movsd   -176(%rbp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lvisc
.LuFR:                                  # F = F_R
        movsd   -248(%rbp), %xmm0
        movsd   %xmm0, (%rbx)
        movsd   -256(%rbp), %xmm0
        movsd   %xmm0, 8(%rbx)
        movsd   -264(%rbp), %xmm0
        movsd   %xmm0, 16(%rbx)
        movsd   -272(%rbp), %xmm0
        movsd   %xmm0, 24(%rbx)
        movsd   -280(%rbp), %xmm0
        movsd   %xmm0, 32(%rbx)
        jmp     .Lvisc
.Lzero:                                 # F = 0 (viscosity still applied)
        pxor    %xmm0, %xmm0
        movsd   %xmm0, (%rbx)
        movsd   %xmm0, 8(%rbx)
        movsd   %xmm0, 16(%rbx)
        movsd   %xmm0, 24(%rbx)
        movsd   %xmm0, 32(%rbx)
.Lvisc:                                 # F += nu*(C_A - C_B)
        movsd   8(%r13), %xmm0          # uA
        subsd   64(%r13), %xmm0         # - uB
        maxsd   c_0(%rip), %xmm0
        mulsd   -72(%rbp), %xmm0        # nu = cvisc*max(uA-uB,0)
        movsd   8(%r13), %xmm1          # EA
        mulsd   %xmm1, %xmm1
        movsd   16(%r13), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r13), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   (%r13), %xmm1
        mulsd   c_h(%rip), %xmm1
        addsd   48(%r13), %xmm1
        movsd   64(%r13), %xmm3         # EB
        mulsd   %xmm3, %xmm3
        movsd   72(%r13), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        movsd   80(%r13), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm3
        mulsd   56(%r13), %xmm3
        mulsd   c_h(%rip), %xmm3
        addsd   104(%r13), %xmm3
        movsd   (%r13), %xmm4           # F0 += nu*(rhoA-rhoB)
        subsd   56(%r13), %xmm4
        mulsd   %xmm0, %xmm4
        addsd   (%rbx), %xmm4
        movsd   %xmm4, (%rbx)
        movsd   (%r13), %xmm4           # F1 += nu*(rhoA*uA-rhoB*uB)
        mulsd   8(%r13), %xmm4
        movsd   56(%r13), %xmm5
        mulsd   64(%r13), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   8(%rbx), %xmm4
        movsd   %xmm4, 8(%rbx)
        movsd   (%r13), %xmm4           # F2 += nu*(rhoA*vA-rhoB*vB)
        mulsd   16(%r13), %xmm4
        movsd   56(%r13), %xmm5
        mulsd   72(%r13), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   16(%rbx), %xmm4
        movsd   %xmm4, 16(%rbx)
        movsd   (%r13), %xmm4           # F3 += nu*(rhoA*wA-rhoB*wB)
        mulsd   24(%r13), %xmm4
        movsd   56(%r13), %xmm5
        mulsd   80(%r13), %xmm5
        subsd   %xmm5, %xmm4
        mulsd   %xmm0, %xmm4
        addsd   24(%rbx), %xmm4
        movsd   %xmm4, 24(%rbx)
        subsd   %xmm3, %xmm1            # F4 += nu*(EA-EB)
        mulsd   %xmm0, %xmm1
        addsd   32(%rbx), %xmm1
        movsd   %xmm1, 32(%rbx)
        add     $56, %r10
        add     $56, %r8
        add     $56, %r13
        add     $40, %rbx
        add     $8, %r9
        dec     %rcx
        jnz     .Lface

        lea     -40(%rbp), %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align 16
andmask:
        .quad   0x7fffffffffffffff      # abs mask (low)
        .quad   0x7fffffffffffffff      # abs mask (high)
c_0:    .double 0.0
c_1:    .double 1.0
c_h:    .double 0.5
c_2:    .double 2.0
c_3:    .double 3.0
c_4:    .double 4.0
c_5:    .double 5.0
c_11:   .double 11.0
c_6:    .double 6.0
c_n1:   .double -1.0
c_n4:   .double -4.0
c_n7:   .double -7.0
c_1312: .double 1.0833333333333333      # 13/12
c_q:    .double 0.25
c_p1:   .double 0.1
c_p6:   .double 0.6
c_p3:   .double 0.3
c_e36:  .double 1e-36
c_e99:  .double 1e-99
c_085:  .double 0.85
c_010:  .double 0.10
c_075:  .double 0.75
c_050:  .double 0.50
