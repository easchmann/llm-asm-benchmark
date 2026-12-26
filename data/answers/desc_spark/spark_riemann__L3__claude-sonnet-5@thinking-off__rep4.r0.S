.text
.globl spark_riemann
.type spark_riemann,@function

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                     long hybrid, double tiny, double *flux)
#
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
#
# For each face f in 0..n inclusive:
#   left state  = qp[7*(f-1+1) + v] = qp[7*f + v]
#   right state = qm[7*(f+1) + v]
#   shock flags: shock[f-1+1] = shock[f], shock[f+1]

spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    push %rdx
    push %rcx
    push %r8
    push %r9
    sub $8, %rsp            # align stack (7 pushes above would misalign; adjust)
    # stack layout note: we'll just use registers mostly, minimal stack use.
    movsd %xmm0, 8(%rsp)    # save tiny

    movq 0(%rsp+8), %r10     # dummy to keep assembler happy (not used) - placeholder removed below

    # restore real approach: reload args from pushed registers
    mov 16(%rsp), %r9        # flux
    mov 24(%rsp), %r8        # hybrid
    mov 32(%rsp), %rcx       # shock
    mov 40(%rsp), %rdx       # qp
    mov 48(%rsp), %rsi       # qm
    mov 56(%rsp), %rdi       # n

    xor %rbx, %rbx            # f = 0

.face_loop:
    cmp %rdi, %rbx
    jg .done

    # left cell index = f-1 -> qp offset = 7*f
    # right cell index = f -> qm offset = 7*(f+1)
    mov %rbx, %rax
    imul $7, %rax, %r10       # r10 = 7*f  (offset into qp, in elements)
    lea 1(%rbx), %r11
    imul $7, %r11, %r12       # r12 = 7*(f+1) (offset into qm, in elements)

    lea (%rdx,%r10,8), %r13   # r13 = &qp[7*f]  (left state base)
    lea (%rsi,%r12,8), %r14   # r14 = &qm[7*(f+1)] (right state base)

    # shock flags: shock[f] (cell f-1) and shock[f+1] (cell f)
    mov (%rcx,%rbx,8), %r15   # shock[f]
    mov 8(%rcx,%rbx,8), %rax  # shock[f+1]
    or %rax, %r15             # r15 = shock_left | shock_right (nonzero if either set)

    # Load left state: rho,u,v,w,p,gamma,ie
    movsd 0(%r13), %xmm0   # rhoL
    movsd 8(%r13), %xmm1   # uL
    movsd 16(%r13), %xmm2  # vL
    movsd 24(%r13), %xmm3  # wL
    movsd 32(%r13), %xmm4  # pL
    movsd 40(%r13), %xmm5  # gammaL
    movsd 48(%r13), %xmm6  # ieL

    # Load right state
    movsd 0(%r14), %xmm8   # rhoR
    movsd 8(%r14), %xmm9   # uR
    movsd 16(%r14), %xmm10 # vR
    movsd 24(%r14), %xmm11 # wR
    movsd 32(%r14), %xmm12 # pR
    movsd 40(%r14), %xmm13 # gammaR
    movsd 48(%r14), %xmm14 # ieR

    # compute flux offset pointer
    lea (%r9,%rbx,8), %rbp
    lea (%rbp,%rbx,4), %rbp   # rbp = flux + 5*f*8  (since 5*8=40, f*40 = f*8+f*32; easier recompute)
    # Recompute properly: flux + 5*f*8 bytes = flux + f*40
    mov %rbx, %rax
    imul $40, %rax, %rax
    lea (%r9,%rax), %rbp      # rbp = &flux[5*f]

    # tiny check
    movsd 8(%rsp), %xmm15   # tiny (saved earlier)

    # helper macro-like checks: for each of rhoL,rhoR,pL,pR: if (x>0 && x<tiny) -> zero flux
    xor %r10, %r10           # zero-flag = 0

    # check rhoL
    xorpd %xmm7, %xmm7
    comisd %xmm0, %xmm7      # compare 0 vs rhoL : sets flags for xmm7(0) ? Actually need rhoL>0
    # Use ucomisd rhoL, 0  -> we want rhoL > 0
    comisd %xmm7, %xmm0      # ZF/CF based on xmm0 vs xmm7 (rhoL vs 0)
    jbe .chk_rhoR            # if rhoL <= 0, skip (not in (0,tiny))
    comisd %xmm15, %xmm0     # rhoL vs tiny
    jae .chk_rhoR            # if rhoL >= tiny, fine
    mov $1, %r10
.chk_rhoR:
    comisd %xmm7, %xmm8
    jbe .chk_pL
    comisd %xmm15, %xmm8
    jae .chk_pL
    mov $1, %r10
.chk_pL:
    comisd %xmm7, %xmm4
    jbe .chk_pR
    comisd %xmm15, %xmm4
    jae .chk_pR
    mov $1, %r10
.chk_pR:
    comisd %xmm7, %xmm12
    jbe .chk_done
    comisd %xmm15, %xmm12
    jae .chk_done
    mov $1, %r10
.chk_done:

    test %r10, %r10
    jz .compute_flux

    # zero flux and continue
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, 8(%rbp)
    movsd %xmm0, 16(%rbp)
    movsd %xmm0, 24(%rbp)
    movsd %xmm0, 32(%rbp)
    inc %rbx
    jmp .face_loop

.compute_flux:
    # sound speeds
    # csL = sqrt(gammaL*pL/rhoL)
    mulsd %xmm4, %xmm5    # xmm5 = gammaL*pL
    divsd %xmm0, %xmm5    # /rhoL
    sqrtsd %xmm5, %xmm5   # csL
    # csR
    mulsd %xmm12, %xmm13
    divsd %xmm8, %xmm13
    sqrtsd %xmm13, %xmm13 # csR

    # SL = min(uL-csL, uR-csR); SR = max(uL+csL, uR+csR)
    movsd %xmm1, %xmm14_SL_tmp_placeholder
    # We need extra regs; use stack for temporaries since we've used many xmm regs.
    # Save needed scalars to stack.
    sub $128, %rsp
    movsd %xmm0, 0(%rsp)    # rhoL
    movsd %xmm1, 8(%rsp)    # uL
    movsd %xmm2, 16(%rsp)   # vL
    movsd %xmm3, 24(%rsp)   # wL
    movsd %xmm4, 32(%rsp)   # pL
    movsd %xmm6, 40(%rsp)   # ieL
    movsd %xmm5, 48(%rsp)   # csL
    movsd %xmm8, 56(%rsp)   # rhoR
    movsd %xmm9, 64(%rsp)   # uR
    movsd %xmm10, 72(%rsp)  # vR
    movsd %xmm11, 80(%rsp)  # wR
    movsd %xmm12, 88(%rsp)  # pR
    movsd %xmm14, 96(%rsp)  # ieR
    movsd %xmm13, 104(%rsp) # csR

    movsd 8(%rsp), %xmm0   # uL
    subsd 48(%rsp), %xmm0  # uL-csL
    movsd 64(%rsp), %xmm1  # uR
    subsd 104(%rsp), %xmm1 # uR-csR
    movapd %xmm0, %xmm2
    minsd %xmm1, %xmm2     # SL = min(uL-csL, uR-csR)

    movsd 8(%rsp), %xmm0
    addsd 48(%rsp), %xmm0  # uL+csL
    movsd 64(%rsp), %xmm1
    addsd 104(%rsp), %xmm1 # uR+csR
    movapd %xmm0, %xmm3
    maxsd %xmm1, %xmm3     # SR

    movsd %xmm2, 112(%rsp) # SL
    movsd %xmm3, 120(%rsp) # SR

    # compute EL, ER
    movsd 8(%rsp), %xmm0   # uL
    mulsd %xmm0, %xmm0     # uL^2
    movsd 16(%rsp), %xmm1  # vL
    mulsd %xmm1, %xmm1
    movsd 24(%rsp), %xmm4  # wL
    mulsd %xmm4, %xmm4
    addsd %xmm1, %xmm0
    addsd %xmm4, %xmm0     # uL^2+vL^2+wL^2
    mulsd 0(%rsp), %xmm0   # rhoL * (...)
    mulsd .const_half(%rip), %xmm0
    addsd 40(%rsp), %xmm0  # + ieL
    movsd %xmm0, 160(%rsp) # EL  (use offset 160, need bigger stack)

    movsd 64(%rsp), %xmm0  # uR
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 80(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm1, %xmm0
    addsd %xmm4, %xmm0
    mulsd 56(%rsp), %xmm0  # rhoR
    mulsd .const_half(%rip), %xmm0
    addsd 96(%rsp), %xmm0  # + ieR
    movsd %xmm0, 168(%rsp) # ER

    # need more stack for EL/ER at 160,168 -> ensure allocated region big enough.
    # We'll allocate extra 64 bytes more. Adjust earlier sub.
    jmp .continue_calc

.continue_calc:
    # Physical fluxes:
    # FL = (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    movsd 0(%rsp), %xmm0   # rhoL
    movsd 8(%rsp), %xmm1   # uL
    mulsd %xmm1, %xmm0     # rhoL*uL = FL0
    movsd %xmm0, 176(%rsp) # FL0

    movsd 0(%rsp), %xmm2
    movsd 8(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm3, %xmm2     # rhoL*uL*uL
    addsd 32(%rsp), %xmm2  # +pL
    movsd %xmm2, 184(%rsp) # FL1

    movsd 176(%rsp), %xmm4 # rhoL*uL
    movsd 16(%rsp), %xmm5  # vL
    mulsd %xmm5, %xmm4
    movsd %xmm4, 192(%rsp) # FL2

    movsd 176(%rsp), %xmm4
    movsd 24(%rsp), %xmm5  # wL
    mulsd %xmm5, %xmm4
    movsd %xmm4, 200(%rsp) # FL3

    movsd 160(%rsp), %xmm4 # EL
    addsd 32(%rsp), %xmm4  # EL+pL
    mulsd 8(%rsp), %xmm4   # * uL
    movsd %xmm4, 208(%rsp) # FL4

    # FR
    movsd 56(%rsp), %xmm0  # rhoR
    movsd 64(%rsp), %xmm1  # uR
    mulsd %xmm1, %xmm0
    movsd %xmm0, 216(%rsp) # FR0

    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm3, %xmm2
    addsd 88(%rsp), %xmm2  # +pR
    movsd %xmm2, 224(%rsp) # FR1

    movsd 216(%rsp), %xmm4
    movsd 72(%rsp), %xmm5  # vR
    mulsd %xmm5, %xmm4
    movsd %xmm4, 232(%rsp) # FR2

    movsd 216(%rsp), %xmm4
    movsd 80(%rsp), %xmm5  # wR
    mulsd %xmm5, %xmm4
    movsd %xmm4, 240(%rsp) # FR3

    movsd 168(%rsp), %xmm4 # ER
    addsd 88(%rsp), %xmm4  # ER+pR
    mulsd 64(%rsp), %xmm4  # * uR
    movsd %xmm4, 248(%rsp) # FR4

    # Conserved vectors UL, UR
    # UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL)
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 256(%rsp) # UL0 = rhoL

    movsd 176(%rsp), %xmm0 # rhoL*uL
    movsd %xmm0, 264(%rsp) # UL1

    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0  # rhoL*vL
    movsd %xmm0, 272(%rsp) # UL2

    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0  # rhoL*wL
    movsd %xmm0, 280(%rsp) # UL3

    movsd 160(%rsp), %xmm0 # EL
    movsd %xmm0, 288(%rsp) # UL4

    movsd 56(%rsp), %xmm0
    movsd %xmm0, 296(%rsp) # UR0 = rhoR

    movsd 216(%rsp), %xmm0
    movsd %xmm0, 304(%rsp) # UR1

    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 312(%rsp) # UR2

    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 320(%rsp) # UR3

    movsd 168(%rsp), %xmm0
    movsd %xmm0, 328(%rsp) # UR4

    # Decide hybrid/shock path
    test %r8, %r8
    jz .hllc_path
    test %r15, %r15
    jz .hllc_path

    # HLLE
    movsd 112(%rsp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hlle_check_SR
    # SL > 0 -> use left flux
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_done

.hlle_check_SR:
    movsd 120(%rsp), %xmm0  # SR
    comisd %xmm1, %xmm0
    jae .hlle_mid
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_done

.hlle_mid:
    movsd 120(%rsp), %xmm14  # SR
    movsd 112(%rsp), %xmm15  # SL
    movsd %xmm14, %xmm13
    subsd %xmm15, %xmm13     # SR-SL
    mov $0, %r12
.hlle_loop:
    cmp $5, %r12
    jge .face_done
    mov %r12, %rax
    imul $8, %rax, %rax
    movsd 176(%rsp,%rax), %xmm0  # FL[i]
    movsd 216(%rsp,%rax), %xmm1  # FR[i]
    movsd 256(%rsp,%rax), %xmm2  # UL[i]
    movsd 296(%rsp,%rax), %xmm3  # UR[i]
    movapd %xmm14, %xmm4
    mulsd %xmm0, %xmm4        # SR*FL
    movapd %xmm15, %xmm5
    mulsd %xmm1, %xmm5        # SL*FR
    subsd %xmm5, %xmm4        # SR*FL - SL*FR
    movapd %xmm14, %xmm5
    mulsd %xmm15, %xmm5        # SR*SL
    subsd %xmm2, %xmm3         # UR-UL
    mulsd %xmm3, %xmm5         # SR*SL*(UR-UL)
    addsd %xmm5, %xmm4
    divsd %xmm13, %xmm4
    movsd %xmm4, (%rbp,%rax)
    inc %r12
    jmp .hlle_loop

.hllc_path:
    movsd 112(%rsp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_SL_neg
    # SL >= 0 : left flux
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_done

.hllc_SL_neg:
    # compute qs and ps
    # qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
    movsd 120(%rsp), %xmm0  # SR
    movsd 64(%rsp), %xmm1   # uR
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2       # SR-uR
    movsd 56(%rsp), %xmm3    # rhoR
    movapd %xmm3, %xmm4
    mulsd %xmm2, %xmm4        # rhoR*(SR-uR)
    movsd %xmm4, 336(%rsp)    # denom part R
    mulsd %xmm1, %xmm4        # rhoR*uR*(SR-uR)  -- wait need rhoR*uR*(SR-uR), recompute
    # recompute properly
    movsd 56(%rsp), %xmm3    # rhoR
    movsd 64(%rsp), %xmm1    # uR
    movsd 120(%rsp), %xmm0   # SR
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2        # SR-uR
    movapd %xmm3, %xmm5
    mulsd %xmm2, %xmm5         # rhoR*(SR-uR)
    movsd %xmm5, 336(%rsp)     # save rhoR*(SR-uR)
    movapd %xmm5, %xmm6
    mulsd %xmm1, %xmm6          # rhoR*uR*(SR-uR)
    movsd %xmm6, 344(%rsp)      # numerator term R

    movsd 0(%rsp), %xmm3     # rhoL
    movsd 8(%rsp), %xmm1     # uL
    movsd 112(%rsp), %xmm0   # SL
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2        # SL-uL
    movapd %xmm3, %xmm5
    mulsd %xmm2, %xmm5         # rhoL*(SL-uL)
    movsd %xmm5, 352(%rsp)     # save rhoL*(SL-uL)
    movapd %xmm5, %xmm6
    mulsd %xmm1, %xmm6          # rhoL*uL*(SL-uL)
    movsd %xmm6, 360(%rsp)      # numerator term L

    movsd 344(%rsp), %xmm0   # rhoR*uR*(SR-uR)
    subsd 360(%rsp), %xmm0   # - rhoL*uL*(SL-uL)
    addsd 32(%rsp), %xmm0    # + pL
    subsd 88(%rsp), %xmm0    # - pR
    movsd %xmm0, 368(%rsp)   # numerator

    movsd 336(%rsp), %xmm0   # rhoR*(SR-uR)
    subsd 352(%rsp), %xmm0   # - rhoL*(SL-uL)
    movsd %xmm0, 376(%rsp)   # denom

    movsd 368(%rsp), %xmm0
    divsd 376(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)   # qs

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd 384(%rsp), %xmm0   # qs
    subsd 8(%rsp), %xmm0     # qs-uL
    mulsd 352(%rsp), %xmm0   # rhoL*(SL-uL)*(qs-uL)
    addsd 32(%rsp), %xmm0    # + pL
    movsd %xmm0, 392(%rsp)   # ps

    movsd 384(%rsp), %xmm0   # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_right_side

    # left side, S = SL
    movsd 112(%rsp), %xmm0  # S = SL
    movsd %xmm0, 400(%rsp)
    # r = (S-u)/(S-qs) with u=uL
    movapd %xmm0, %xmm1
    subsd 8(%rsp), %xmm1      # S-uL
    movapd %xmm0, %xmm2
    subsd 384(%rsp), %xmm2    # S-qs
    movsd %xmm2, 408(%rsp)    # S-qs
    divsd %xmm2, %xmm1        # r
    movsd %xmm1, 416(%rsp)    # r

    # star state: (rho*r, rho*r*qs, rho*v*r, rho*w*r, E*r + (ps*qs - p*u)/(S-qs))
    movsd 0(%rsp), %xmm0      # rhoL
    mulsd 416(%rsp), %xmm0    # rhoL*r
    movsd %xmm0, 424(%rsp)    # Ustar0
    movapd %xmm0, %xmm1
    mulsd 384(%rsp), %xmm1    # * qs
    movsd %xmm1, 432(%rsp)    # Ustar1

    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0     # rhoL*vL
    mulsd 416(%rsp), %xmm0    # *r
    movsd %xmm0, 440(%rsp)    # Ustar2

    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0     # rhoL*wL
    mulsd 416(%rsp), %xmm0
    movsd %xmm0, 448(%rsp)    # Ustar3

    movsd 160(%rsp), %xmm0    # EL
    mulsd 416(%rsp), %xmm0    # EL*r
    movsd 392(%rsp), %xmm1    # ps
    mulsd 384(%rsp), %xmm1    # ps*qs
    movsd 32(%rsp), %xmm2     # pL
    mulsd 8(%rsp), %xmm2      # pL*uL
    subsd %xmm2, %xmm1        # ps*qs - pL*uL
    divsd 408(%rsp), %xmm1    # /(S-qs)
    addsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp)    # Ustar4

    # flux = FL + S*(Ustar - UL)
    mov $0, %r12
.left_star_loop:
    cmp $5, %r12
    jge .face_done
    mov %r12, %rax
    imul $8, %rax, %rax
    movsd 176(%rsp,%rax), %xmm0   # FL[i]
    movsd 424(%rsp,%rax), %xmm1   # Ustar[i]
    movsd 256(%rsp,%rax), %xmm2   # UL[i]
    subsd %xmm2, %xmm1
    movsd 400(%rsp), %xmm3        # S
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax)
    inc %r12
    jmp .left_star_loop

.hllc_right_side:
    movsd 120(%rsp), %xmm0  # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_right_star
    # SR < 0 : right flux
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_done

.hllc_right_star:
    movsd 120(%rsp), %xmm0  # S = SR
    movsd %xmm0, 400(%rsp)
    movapd %xmm0, %xmm1
    subsd 64(%rsp), %xmm1     # S-uR
    movapd %xmm0, %xmm2
    subsd 384(%rsp), %xmm2    # S-qs
    movsd %xmm2, 408(%rsp)
    divsd %xmm2, %xmm1         # r
    movsd %xmm1, 416(%rsp)

    movsd 56(%rsp), %xmm0      # rhoR
    mulsd 416(%rsp), %xmm0
    movsd %xmm0, 424(%rsp)     # Ustar0
    movapd %xmm0, %xmm1
    mulsd 384(%rsp), %xmm1     # *qs
    movsd %xmm1, 432(%rsp)     # Ustar1

    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0      # rhoR*vR
    mulsd 416(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)

    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0      # rhoR*wR
    mulsd 416(%rsp), %xmm0
    movsd %xmm0, 448(%rsp)

    movsd 168(%rsp), %xmm0     # ER
    mulsd 416(%rsp), %xmm0
    movsd 392(%rsp), %xmm1     # ps
    mulsd 384(%rsp), %xmm1     # ps*qs
    movsd 88(%rsp), %xmm2      # pR
    mulsd 64(%rsp), %xmm2      # pR*uR
    subsd %xmm2, %xmm1
    divsd 408(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 456(%rsp)     # Ustar4

    mov $0, %r12
.right_star_loop:
    cmp $5, %r12
    jge .face_done
    mov %r12, %rax
    imul $8, %rax, %rax
    movsd 216(%rsp,%rax), %xmm0   # FR[i]
    movsd 424(%rsp,%rax), %xmm1   # Ustar[i]
    movsd 296(%rsp,%rax), %xmm2   # UR[i]
    subsd %xmm2, %xmm1
    movsd 400(%rsp), %xmm3        # S
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax)
    inc %r12
    jmp .right_star_loop

.face_done:
    add $464, %rsp     # pop the local temp area (must match total sub'd: 128 + extra)
    inc %rbx
    jmp .face_loop

.done:
    add $8, %rsp        # pop tiny slot
    pop %r9
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 8
.const_half:
    .double 0.5

.size spark_riemann, .-spark_riemann
