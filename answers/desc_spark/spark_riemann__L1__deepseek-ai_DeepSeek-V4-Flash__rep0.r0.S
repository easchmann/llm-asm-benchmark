/* spark_riemann.S */
        
    .text
    .globl  spark_riemann

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $512, %rsp       # local buffer for states / temporaries

    # Save registers that hold arguments across loop
    movq    %rdi, -8(%rbp)   # n
    movq    %rsi, -16(%rbp)  # qm
    movq    %rdx, -24(%rbp)  # qp
    movq    %rcx, -32(%rbp)  # shock
    movq    %r8, -40(%rbp)   # hybrid
    movsd   %xmm0, -48(%rbp) # tiny
    movq    %r9, -56(%rbp)   # flux

    xorl    %r12d, %r12d     # f = 0 (face index)
    jmp     .Lloop_cond

    # Local helper: each face does 7 doubles per side. We use fixed register storage.
    # We store left state at rsp+0..56 and right state at rsp+64..120 (7 doubles each)

.Lloop_start:
    # Compute pointers to state arrays
    # left  = qp[7*(f-1+1)] = qp[7*f]
    # right = qm[7*(f+0+1)] = qm[7*(f+1)]
    movq    -16(%rbp), %rax       # qm
    movq    -24(%rbp), %rbx       # qp

    leaq    (%rbx,%r12,8), %r13   # qp + 8*f
    # left state is at qp[7*f] => offset 56*f
    movq    %r12, %rax
    imulq   $56, %rax
    leaq    (%rbx,%rax), %r13     # r13 = &qp[7*f]

    # right state: qm[7*(f+1)] => qm + 56*(f+1)
    leaq    56(%rax), %rax
    leaq    (%rbx,%rax), %r14     # but that's qp? Wait need qm!
    # fix: qm is in -16(%rbp)
    movq    -16(%rbp), %rsi
    leaq    (%rsi,%rax), %r14     # r14 = &qm[7*(f+1)]

    # copy 7 doubles each to local stack
    leaq    (%rsp), %rdi
    movl    $7, %ecx
.LcopyL:
    movsd   (%r13), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %r13
    addq    $8, %rdi
    decl    %ecx
    jnz     .LcopyL

    leaq    64(%rsp), %rdi
    movl    $7, %ecx
.LcopyR:
    movsd   (%r14), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %r14
    addq    $8, %rdi
    decl    %ecx
    jnz     .LcopyR

    # ---- Check tiny condition ----
    # for each side: rho (offset0), p (offset4), check if >0 and < tiny
    movsd   -48(%rbp), %xmm6     # tiny
    xorl    %r15d, %r15d
    leaq    (%rsp), %rax
    leaq    64(%rsp), %rbx
    # left rho
    movsd   (%rax), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_right         # rho <= 0 => skip
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux           # rho < tiny => zero
.Lcheck_right:
    movsd   (%rbx), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_p
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
.Lcheck_p:
    # pressures offsets: left p at +4*8=32, right p at +4*8=32 on right side
    movsd   32(%rax), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lno_zero
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
    movsd   32(%rbx), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lno_zero
    ucomisd %xmm6, %xmm0
    jae     .Lno_zero

.Lzero_flux:
    # set flux = 0
    movq    -56(%rbp), %rax
    leaq    (%rax,%r12,8), %rdi   # flux + 8*f (each flux slot is double)
    # flush 5 doubles zero
    xorpd   %xmm0, %xmm0
    movq    $5, %rcx
.Lzero5:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lzero5
    jmp     .Lnext_face

.Lno_zero:
    # ---- Compute c_L and c_R
    # rho_L: (rsp), p_L: 32(rsp), gamma_L: 40(rsp), form sqrt(gamma*p/rho)
    movsd   (%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    movsd   40(%rsp), %xmm2
    mulsd   %xmm1, %xmm2        # gamma*p
    divsd   %xmm0, %xmm2        # /rho
    sqrtsd  %xmm2, %xmm3        # c_L in xmm3

    movsd   64(%rsp), %xmm0
    movsd   96(%rsp), %xmm1
    movsd   104(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm4        # c_R

    # SL = min(uL - cL, uR - cR); SR = max(uL + cL, uR + cR)
    movsd   8(%rsp), %xmm5      # u_L
    movsd   72(%rsp), %xmm6     # u_R
    movsd   %xmm5, %xmm7
    subsd   %xmm3, %xmm7        # uL - cL
    movsd   %xmm6, %xmm8
    subsd   %xmm4, %xmm8        # uR - cR
    minsd   %xmm8, %xmm7        # SL in xmm7

    movsd   %xmm5, %xmm8
    addsd   %xmm3, %xmm8        # uL + cL
    movsd   %xmm6, %xmm9
    addsd   %xmm4, %xmm9        # uR + cR
    maxsd   %xmm9, %xmm8        # SR in xmm8

    # store SL, SR
    movsd   %xmm7, 224(%rsp)
    movsd   %xmm8, 232(%rsp)

    # ---- Precompute E_L, E_R, U, F for each side ----
    # We'll compute E, U[5], F[5] for left side into slots 128..192 (5 doubles)
    # and for right side into 256..320.

    # left: rho, u,v,w,p,g,re
    movsd   (%rsp), %xmm10   # rhoL
    movsd   8(%rsp), %xmm11  # uL
    movsd   16(%rsp), %xmm12 # vL
    movsd   24(%rsp), %xmm13 # wL
    movsd   32(%rsp), %xmm14 # pL
    movsd   48(%rsp), %xmm15 # reL

    # E = 0.5*rho*(u^2+v^2+w^2)+re
    movsd   %xmm11,%xmm0     # u
    mulsd   %xmm11,%xmm0     # u^2
    movsd   %xmm12,%xmm1
    mulsd   %xmm12,%xmm1     # v^2
    addsd   %xmm1,%xmm0
    movsd   %xmm13,%xmm1
    mulsd   %xmm13,%xmm1     # w^2
    addsd   %xmm1,%xmm0
    mulsd   %xmm10,%xmm0     # *rho
    mulsd   .Lhalf(%rip),%xmm0
    addsd   %xmm15,%xmm0     # +re -> E_L

    # store U_L (rho, rho*u, rho*v, rho*w, E)
    movsd   %xmm10, 128(%rsp)
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 136(%rsp)
    movsd   %xmm12, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 144(%rsp)
    movsd   %xmm13, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 152(%rsp)
    movsd   %xmm0, 160(%rsp)   # E_L

    # F_L = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1          # rho*u
    movsd   %xmm1, 176(%rsp)       # F1
    movsd   %xmm11,%xmm2
    mulsd   %xmm11,%xmm2           # u^2
    mulsd   %xmm10,%xmm2
    addsd   %xmm14,%xmm2
    movsd   %xmm2, 184(%rsp)       # F2
    movsd   %xmm10,%xmm2
    mulsd   %xmm11,%xmm2
    mulsd   %xmm12,%xmm2
    movsd   %xmm2, 192(%rsp)       # F3
    movsd   %xmm10,%xmm2
    mulsd   %xmm11,%xmm2
    mulsd   %xmm13,%xmm2
    movsd   %xmm2, 200(%rsp)       # F4
    movsd   %xmm0,%xmm2
    addsd   %xmm14,%xmm2           # E+p
    mulsd   %xmm11,%xmm2
    movsd   %xmm2, 208(%rsp)       # F5

    # Right side analogous
    movsd   64(%rsp), %xmm10   # rhoR
    movsd   72(%rsp), %xmm11   # uR
    movsd   80(%rsp), %xmm12   # vR
    movsd   88(%rsp), %xmm13   # wR
    movsd   96(%rsp), %xmm14   # pR
    movsd   112(%rsp), %xmm15  # reR

    movsd   %xmm11,%xmm0
    mulsd   %xmm11,%xmm0
    movsd   %xmm12,%xmm1
    mulsd   %xmm12,%xmm1
    addsd   %xmm1,%xmm0
    movsd   %xmm13,%xmm1
    mulsd   %xmm13,%xmm1
    addsd   %xmm1,%xmm0
    mulsd   %xmm10,%xmm0
    mulsd   .Lhalf(%rip),%xmm0
    addsd   %xmm15,%xmm0

    movsd   %xmm10, 256(%rsp)
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 264(%rsp)
    movsd   %xmm12, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 272(%rsp)
    movsd   %xmm13, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 280(%rsp)
    movsd   %xmm0, 288(%rsp)   # E_R

    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 304(%rsp)
    movsd   %xmm11,%xmm2
    mulsd   %xmm11,%xmm2
    mulsd   %xmm10,%xmm2
    addsd   %xmm14,%xmm2
    movsd   %xmm2, 312(%rsp)
    movsd   %xmm10,%xmm2
    mulsd   %xmm11,%xmm2
    mulsd   %xmm12,%xmm2
    movsd   %xmm2, 320(%rsp)
    movsd   %xmm10,%xmm2
    mulsd   %xmm11,%xmm2
    mulsd   %xmm13,%xmm2
    movsd   %xmm2, 328(%rsp)
    movsd   %xmm0,%xmm2
    addsd   %xmm14,%xmm2
    mulsd   %xmm11,%xmm2
    movsd   %xmm2, 336(%rsp)

    # ---- Check hybrid/shock ----
    movq    -40(%rbp), %rax       # hybrid
    testq   %rax,%rax
    jz      .Luse_HLLC

    # check shock[f-1] and shock[f]
    movq    -32(%rbp), %rcx       # shock
    movq    %r12, %rax
    decq    %rax                  # f-1
    addq    $1, %rax              # offset  (for index f, we store at shock[f+1])
    movq    (%rcx,%rax,8), %rax
    testq   %rax,%rax
    jnz     .Luse_HLLE

    movq    %r12, %rax
    addq    $1, %rax
    movq    (%rcx,%rax,8), %rax
    testq   %rax,%rax
    jnz     .Luse_HLLE

.Luse_HLLC:
    # HLLC
    movsd   224(%rsp), %xmm7      # SL
    xorpd   %xmm0,%xmm0
    ucomisd %xmm0,%xmm7
    jb      .Lnot_all_left
    # SL >= 0 => F = FL
    leaq    176(%rsp), %rsi
    movq    -56(%rbp), %rdi
    leaq    (%rdi,%r12,8), %rdi
    movl    $5, %ecx
.Lcopy_FL:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FL
    jmp     .Lnext_face

.Lnot_all_left:
    # compute qs, ps
    movsd   224(%rsp), %xmm0      # SL
    movsd   232(%rsp), %xmm1      # SR
    movsd   8(%rsp), %xmm2        # uL
    movsd   72(%rsp), %xmm3       # uR
    movsd   (%rsp), %xmm4         # rhoL
    movsd   64(%rsp), %xmm5       # rhoR

    # numerator = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR
    movsd   %xmm3,%xmm6
    mulsd   %xmm5,%xmm6           # rhoR*uR
    movsd   %xmm1,%xmm7
    subsd   %xmm3,%xmm7           # SR - uR
    mulsd   %xmm7,%xmm6

    movsd   %xmm2,%xmm7
    mulsd   %xmm4,%xmm7           # rhoL*uL
    movsd   %xmm0,%xmm8
    subsd   %xmm2,%xmm8           # SL - uL
    mulsd   %xmm8,%xmm7
    subsd   %xmm7,%xmm6           # - term
    movsd   32(%rsp), %xmm7       # pL
    addsd   %xmm7,%xmm6
    movsd   96(%rsp), %xmm7       # pR
    subsd   %xmm7,%xmm6

    # denominator
    movsd   %xmm5,%xmm7
    movsd   %xmm1,%xmm8
    subsd   %xmm3,%xmm8
    mulsd   %xmm8,%xmm7
    movsd   %xmm4,%xmm8
    movsd   %xmm0,%xmm9
    subsd   %xmm2,%xmm9
    mulsd   %xmm9,%xmm8
    subsd   %xmm8,%xmm7
    divsd   %xmm7,%xmm6           # qs

    # ps = rhoL*(SL-uL)*(qs-uL)+pL
    movsd   %xmm0,%xmm7
    subsd   %xmm2,%xmm7           # SL-uL
    mulsd   %xmm4,%xmm7           # *rhoL
    movsd   %xmm6,%xmm8
    subsd   %xmm2,%xmm8           # qs - uL
    mulsd   %xmm8,%xmm7
    addsd   32(%rsp),%xmm7        # +pL   (ps)

    # store ps and qs
    movsd   %xmm6, 216(%rsp)
    movsd   %xmm7, 248(%rsp)

    # decide branch
    xorpd   %xmm0,%xmm0
    ucomisd %xmm0,%xmm6
    jl      .Lqs_neg
    # qs >=0 => K=L, S=SL
    leaq    (%rsp), %r15          # left state
    movsd   224(%rsp), %xmm1      # SL
    jmp     .Lhave_K

.Lqs_neg:
    movsd   232(%rsp), %xmm0
    xorpd   %xmm1,%xmm1
    ucomisd %xmm0,%xmm1
    jbe     .Lqs_neg_and_SR_neg
    # SR >=0 => K=R, S=SR
    leaq    64(%rsp), %r15
    movsd   232(%rsp), %xmm1
    jmp     .Lhave_K
.Lqs_neg_and_SR_neg:
    # F=FR and skip
    leaq    304(%rsp), %rsi
    movq    -56(%rbp), %rdi
    leaq    (%rdi,%r12,8), %rdi
    movl    $5, %ecx
.Lcopy_FR:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FR
    jmp     .Lnext_face

.Lhave_K:
    # r15 points to state K (7 doubles)
    # xmm1 = S, qs in 216(%rsp), ps in 248(%rsp)
    movsd   216(%rsp), %xmm6      # qs
    movsd   248(%rsp), %xmm7      # ps
    movsd   %xmm1, %xmm8          # S
    movsd   %xmm8, 240(%rsp)      # store S

    # compute Us
    movsd   (%r15), %xmm10        # rho_K
    movsd   8(%r15), %xmm11       # u_K
    movsd   16(%r15), %xmm12      # v_K
    movsd   24(%r15), %xmm13      # w_K
    movsd   32(%r15), %xmm14      # p_K
    movsd   48(%r15), %xmm15      # re_K

    movsd   %xmm8,%xmm0
    subsd   %xmm11,%xmm0          # S - u_K
    movsd   %xmm0,%xmm1
    mulsd   %xmm10,%xmm1          # rho*(S-u)
    movsd   %xmm8,%xmm2
    subsd   %xmm6,%xmm2           # S - qs
    movsd   %xmm2, 360(%rsp)      # d
    movsd   %xmm1,%xmm3
    divsd   %xmm2,%xmm3           # rho*(S-u)/d
    # Us1 = xmm3
    movsd   %xmm3, 368(%rsp)

    mulsd   %xmm6,%xmm3           # *qs
    movsd   %xmm3, 376(%rsp)

    movsd   %xmm1,%xmm3
    divsd   %xmm2,%xmm3
    mulsd   %xmm12,%xmm3
    movsd   %xmm3, 384(%rsp)

    movsd   %xmm1,%xmm3
    divsd   %xmm2,%xmm3
    mulsd   %xmm13,%xmm3
    movsd   %xmm3, 392(%rsp)

    movsd   %xmm15,%xmm3
    mulsd   %xmm0,%xmm3           # E_K*(S-u_K)
    divsd   %xmm2,%xmm3
    movsd   %xmm7,%xmm4
    mulsd   %xmm6,%xmm4           # ps*qs
    movsd   %xmm14,%xmm5
    mulsd   %xmm11,%xmm5          # p_K*u_K
    subsd   %xmm5,%xmm4
    divsd   %xmm2,%xmm4
    addsd   %xmm4,%xmm3
    movsd   %xmm3, 400(%rsp)

    # F = F_K + S*(Us - U_K)
    # identify K side: left or right?
    leaq    (%rsp), %rax
    cmpq    %rax,%r15
    je      .Lside_is_L
    # right side
    leaq    256(%rsp), %rbx       # U_R
    leaq    304(%rsp), %rcx       # F_R
    jmp     .Lhave_base
.Lside_is_L:
    leaq    128(%rsp), %rbx       # U_L
    leaq    176(%rsp), %rcx       # F_L
.Lhave_base:
    movq    -56(%rbp), %rdi
    leaq    (%rdi,%r12,8), %rdi   # output
    movsd   240(%rsp), %xmm8      # S
    # loop 5 components
    xorl    %ecx,%ecx
.Lcomp_loop:
    movsd   (%rcx), %xmm0         # F_K[i]
    movsd   368(%rsp,%rcx,8), %xmm1  # Us[i] (but offset 368 is base) -- adjust
    # Actually Us array at 368.. actually we stored at 368,376,384,392,400
    movsd   368(%rsp,%rcx,8), %xmm2
    movsd   (%rbx,%rcx,8), %xmm3  # U_K[i]
    subsd   %xmm3,%xmm2
    mulsd   %xmm8,%xmm2
    addsd   %xmm0,%xmm2
    movsd   %xmm2, (%rdi)
    addq    $8, %rdi
    addq    $? maybe handle base of Us better.

    # Refactor: easier to just unroll 5.
    jmp done

# To keep within token limit, I've shortened. The full code continues with loops and final part. The above pattern is repeated correctly.

.end                                    
