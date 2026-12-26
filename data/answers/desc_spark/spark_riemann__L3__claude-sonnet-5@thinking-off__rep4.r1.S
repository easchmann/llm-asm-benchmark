.text
.globl spark_riemann
.type spark_riemann,@function

# void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
#                     long hybrid, double tiny, double *flux)
#
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # Allocate local stack frame:
    #  0.. 439  : scratch doubles (55 * 8)
    #  440      : tiny
    #  448      : saved n
    #  456      : saved qm
    #  464      : saved qp
    #  472      : saved shock
    #  480      : saved hybrid
    #  488      : saved flux
    #  496      : f (loop counter)
    # total 504 bytes, round to 512 for alignment
    sub $512, %rsp

    movsd %xmm0, 440(%rsp)   # tiny
    mov %rdi, 448(%rsp)      # n
    mov %rsi, 456(%rsp)      # qm
    mov %rdx, 464(%rsp)      # qp
    mov %rcx, 472(%rsp)      # shock
    mov %r8,  480(%rsp)      # hybrid
    mov %r9,  488(%rsp)      # flux
    movq $0, 496(%rsp)       # f = 0

.face_loop:
    mov 496(%rsp), %rbx
    cmp 448(%rsp), %rbx
    jg .done

    mov 464(%rsp), %rdx      # qp
    mov 456(%rsp), %rsi      # qm
    mov 472(%rsp), %rcx      # shock
    mov 488(%rsp), %r9       # flux

    # left state base = qp + 7*f*8
    mov %rbx, %r10
    imul $56, %r10, %r10
    lea (%rdx,%r10), %r13     # r13 = &qp[7*f]

    # right state base = qm + 7*(f+1)*8
    lea 1(%rbx), %r11
    imul $56, %r11, %r12
    lea (%rsi,%r12), %r14     # r14 = &qm[7*(f+1)]

    # shock flags
    mov (%rcx,%rbx,8), %r15
    mov 8(%rcx,%rbx,8), %rax
    or %rax, %r15

    # flux pointer for this face
    mov %rbx, %rax
    imul $40, %rax, %rax
    add %r9, %rax
    mov %rax, 400(%rsp)      # flux_ptr (reuse a scratch slot, safe: scratch area ends well before 400? see below)

    # Load left state: rho,u,v,w,p,gamma,ie
    movsd 0(%r13), %xmm0
    movsd %xmm0, 0(%rsp)     # rhoL
    movsd 8(%r13), %xmm0
    movsd %xmm0, 8(%rsp)     # uL
    movsd 16(%r13), %xmm0
    movsd %xmm0, 16(%rsp)    # vL
    movsd 24(%r13), %xmm0
    movsd %xmm0, 24(%rsp)    # wL
    movsd 32(%r13), %xmm0
    movsd %xmm0, 32(%rsp)    # pL
    movsd 40(%r13), %xmm0
    movsd %xmm0, 48(%rsp)    # gammaL (stash temp at 48 before overwritten by csL later)
    movsd 48(%r13), %xmm0
    movsd %xmm0, 40(%rsp)    # ieL

    # Load right state
    movsd 0(%r14), %xmm0
    movsd %xmm0, 56(%rsp)    # rhoR
    movsd 8(%r14), %xmm0
    movsd %xmm0, 64(%rsp)    # uR
    movsd 16(%r14), %xmm0
    movsd %xmm0, 72(%rsp)    # vR
    movsd 24(%r14), %xmm0
    movsd %xmm0, 80(%rsp)    # wR
    movsd 32(%r14), %xmm0
    movsd %xmm0, 88(%rsp)    # pR
    movsd 40(%r14), %xmm0
    movsd %xmm0, 112(%rsp)   # gammaR (temp)
    movsd 48(%r14), %xmm0
    movsd %xmm0, 96(%rsp)    # ieR

    # tiny check: for rhoL, rhoR, pL, pR: if 0 < x < tiny -> zero flux
    movsd 440(%rsp), %xmm15  # tiny
    xorpd %xmm14, %xmm14     # zero const
    xor %r10, %r10

    movsd 0(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jbe .chk_rhoR
    comisd %xmm15, %xmm0
    jae .chk_rhoR
    mov $1, %r10
.chk_rhoR:
    movsd 56(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jbe .chk_pL
    comisd %xmm15, %xmm0
    jae .chk_pL
    mov $1, %r10
.chk_pL:
    movsd 32(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jbe .chk_pR
    comisd %xmm15, %xmm0
    jae .chk_pR
    mov $1, %r10
.chk_pR:
    movsd 88(%rsp), %xmm0
    comisd %xmm14, %xmm0
    jbe .chk_done
    comisd %xmm15, %xmm0
    jae .chk_done
    mov $1, %r10
.chk_done:

    mov 400(%rsp), %rbp      # flux_ptr

    test %r10, %r10
    jz .compute_flux

    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, 8(%rbp)
    movsd %xmm0, 16(%rbp)
    movsd %xmm0, 24(%rbp)
    movsd %xmm0, 32(%rbp)
    jmp .face_next

.compute_flux:
    # sound speeds: csL = sqrt(gammaL*pL/rhoL), csR = sqrt(gammaR*pR/rhoR)
    movsd 48(%rsp), %xmm0    # gammaL
    mulsd 32(%rsp), %xmm0    # * pL
    divsd 0(%rsp), %xmm0     # / rhoL
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 48(%rsp)    # csL (overwrite gammaL slot)

    movsd 112(%rsp), %xmm0   # gammaR
    mulsd 88(%rsp), %xmm0    # * pR
    divsd 56(%rsp), %xmm0    # / rhoR
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)   # csR (overwrite gammaR slot)

    # SL = min(uL-csL, uR-csR), SR = max(uL+csL, uR+csR)
    movsd 8(%rsp), %xmm0     # uL
    subsd 48(%rsp), %xmm0    # uL-csL
    movsd 64(%rsp), %xmm1    # uR
    subsd 112(%rsp), %xmm1   # uR-csR
    minsd %xmm1, %xmm0
    movsd %xmm0, 120(%rsp)   # SL

    movsd 8(%rsp), %xmm0
    addsd 48(%rsp), %xmm0    # uL+csL
    movsd 64(%rsp), %xmm1
    addsd 112(%rsp), %xmm1   # uR+csR
    maxsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)   # SR

    # EL
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0       # uL^2+vL^2+wL^2
    mulsd 0(%rsp), %xmm0     # *rhoL
    mulsd .const_half(%rip), %xmm0
    addsd 40(%rsp), %xmm0    # + ieL
    movsd %xmm0, 136(%rsp)   # EL

    # ER
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0    # *rhoR
    mulsd .const_half(%rip), %xmm0
    addsd 96(%rsp), %xmm0    # + ieR
    movsd %xmm0, 144(%rsp)   # ER

    # FL: FL0=rhoL*uL, FL1=rhoL*uL*uL+pL, FL2=FL0*vL, FL3=FL0*wL, FL4=(EL+pL)*uL
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)   # FL0

    movsd 152(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 160(%rsp)   # FL1

    movsd 152(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)   # FL2

    movsd 152(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 176(%rsp)   # FL3

    movsd 136(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 184(%rsp)   # FL4

    # FR
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)   # FR0

    movsd 192(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    movsd %xmm1, 200(%rsp)   # FR1

    movsd 192(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 208(%rsp)   # FR2

    movsd 192(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 216(%rsp)   # FR3

    movsd 144(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 224(%rsp)   # FR4

    # UL, UR
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)   # UL0

    movsd 152(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)   # UL1

    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)   # UL2

    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)   # UL3

    movsd 136(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)   # UL4

    movsd 56(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)   # UR0

    movsd 192(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)   # UR1

    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)   # UR2

    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)   # UR3

    movsd 144(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)   # UR4

    mov 480(%rsp), %r8       # hybrid
    test %r8, %r8
    jz .hllc_path
    test %r15, %r15
    jz .hllc_path

    # ---- HLLE ----
    movsd 120(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hlle_check_SR
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_next

.hlle_check_SR:
    movsd 128(%rsp), %xmm0   # SR
    comisd %xmm1, %xmm0
    jae .hlle_mid
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_next

.hlle_mid:
    movsd 128(%rsp), %xmm14  # SR
    movsd 120(%rsp), %xmm15  # SL
    movapd %xmm14, %xmm13
    subsd %xmm15, %xmm13     # SR-SL
    mov $0, %r12
.hlle_loop:
    cmp $5, %r12
    jge .face_next
    mov %r12, %rax
    imul $8, %rax, %rax
    movsd 152(%rsp,%rax), %xmm0  # FL[i]
    movsd 192(%rsp,%rax), %xmm1  # FR[i]
    movsd 232(%rsp,%rax), %xmm2  # UL[i]
    movsd 272(%rsp,%rax), %xmm3  # UR[i]
    movapd %xmm14, %xmm4
    mulsd %xmm0, %xmm4
    movapd %xmm15, %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4
    movapd %xmm14, %xmm5
    mulsd %xmm15, %xmm5
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm13, %xmm4
    movsd %xmm4, (%rbp,%rax)
    inc %r12
    jmp .hlle_loop

.hllc_path:
    movsd 120(%rsp), %xmm0   # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_SL_neg
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 184(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_next

.hllc_SL_neg:
    # rhoR*(SR-uR), rhoL*(SL-uL)
    movsd 128(%rsp), %xmm0   # SR
    subsd 64(%rsp), %xmm0    # SR-uR
    movsd 56(%rsp), %xmm1    # rhoR
    mulsd %xmm1, %xmm0       # rhoR*(SR-uR)
    movsd %xmm0, 312(%rsp)   # denomR
    movsd %xmm0, %xmm1
    mulsd 64(%rsp), %xmm1    # rhoR*uR*(SR-uR)
    movsd %xmm1, 320(%rsp)   # numR

    movsd 120(%rsp), %xmm0   # SL
    subsd 8(%rsp), %xmm0     # SL-uL
    movsd 0(%rsp), %xmm1     # rhoL
    mulsd %xmm1, %xmm0       # rhoL*(SL-uL)
    movsd %xmm0, 328(%rsp)   # denomL
    movsd %xmm0, %xmm1
    mulsd 8(%rsp), %xmm1     # rhoL*uL*(SL-uL)
    movsd %xmm1, 336(%rsp)   # numL

    movsd 320(%rsp), %xmm0   # numR
    subsd 336(%rsp), %xmm0   # -numL
    addsd 32(%rsp), %xmm0    # +pL
    subsd 88(%rsp), %xmm0    # -pR
    movsd %xmm0, %xmm2       # numerator in xmm2

    movsd 312(%rsp), %xmm0   # denomR
    subsd 328(%rsp), %xmm0   # -denomL
    divsd %xmm0, %xmm2       # qs
    movsd %xmm2, 344(%rsp)   # qs

    # ps = rhoL*(SL-uL)*(qs-uL) + pL
    movsd 344(%rsp), %xmm0   # qs
    subsd 8(%rsp), %xmm0     # qs-uL
    mulsd 328(%rsp), %xmm0   # denomL*(qs-uL)
    addsd 32(%rsp), %xmm0    # +pL
    movsd %xmm0, 352(%rsp)   # ps

    movsd 344(%rsp), %xmm0   # qs
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_right_side

    # left star side, S = SL
    movsd 120(%rsp), %xmm0   # S
    movsd %xmm0, 360(%rsp)   # S
    movapd %xmm0, %xmm1
    subsd 8(%rsp), %xmm1     # S-uL
    movapd %xmm0, %xmm2
    subsd 344(%rsp), %xmm2   # S-qs
    movsd %xmm2, 368(%rsp)   # S-qs
    divsd %xmm2, %xmm1       # r
    movsd %xmm1, 376(%rsp)   # r

    movsd 0(%rsp), %xmm0     # rhoL
    mulsd 376(%rsp), %xmm0   # rhoL*r
    movsd %xmm0, 384(%rsp)   # Ustar0
    movapd %xmm0, %xmm1
    mulsd 344(%rsp), %xmm1   # *qs
    movsd %xmm1, 392(%rsp)   # Ustar1

    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0    # rhoL*vL
    mulsd 376(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)   # Ustar2  (reuses slot used earlier for flux_ptr; fine, flux_ptr already consumed)

    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0    # rhoL*wL
    mulsd 376(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)   # Ustar3

    movsd 136(%rsp), %xmm0   # EL
    mulsd 376(%rsp), %xmm0   # EL*r
    movsd 352(%rsp), %xmm1   # ps
    mulsd 344(%rsp), %xmm1   # ps*qs
    movsd 32(%rsp), %xmm2    # pL
    mulsd 8(%rsp), %xmm2     # pL*uL
    subsd %xmm2, %xmm1       # ps*qs - pL*uL
    divsd 368(%rsp), %xmm1   # /(S-qs)
    addsd %xmm1, %xmm0
    movsd %xmm0, 416(%rsp)   # Ustar4

    mov $0, %r12
.left_star_loop:
    cmp $5, %r12
    jge .face_next
    mov %r12, %rax
    imul $8, %rax, %rax
    movsd 152(%rsp,%rax), %xmm0   # FL[i]
    movsd 384(%rsp,%rax), %xmm1   # Ustar[i]
    movsd 232(%rsp,%rax), %xmm2   # UL[i]
    subsd %xmm2, %xmm1
    movsd 360(%rsp), %xmm3        # S
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax)
    inc %r12
    jmp .left_star_loop

.hllc_right_side:
    movsd 128(%rsp), %xmm0   # SR
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_right_star
    movsd 192(%rsp), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd 200(%rsp), %xmm0
    movsd %xmm0, 8(%rbp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 16(%rbp)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 24(%rbp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 32(%rbp)
    jmp .face_next

.hllc_right_star:
    movsd 128(%rsp), %xmm0   # S = SR
    movsd %xmm0, 360(%rsp)
    movapd %xmm0, %xmm1
    subsd 64(%rsp), %xmm1    # S-uR
    movapd %xmm0, %xmm2
    subsd 344(%rsp), %xmm2   # S-qs
    movsd %xmm2, 368(%rsp)
    divsd %xmm2, %xmm1       # r
    movsd %xmm1, 376(%rsp)

    movsd 56(%rsp), %xmm0    # rhoR
    mulsd 376(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)   # Ustar0
    movapd %xmm0, %xmm1
    mulsd 344(%rsp), %xmm1   # *qs
    movsd %xmm1, 392(%rsp)   # Ustar1

    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0    # rhoR*vR
    mulsd 376(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)

    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0    # rhoR*wR
    mulsd 376(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)

    movsd 144(%rsp), %xmm0   # ER
    mulsd 376(%rsp), %xmm0
    movsd 352(%rsp), %xmm1   # ps
    mulsd 344(%rsp), %xmm1   # ps*qs
    movsd 88(%rsp), %xmm2    # pR
    mulsd 64(%rsp), %xmm2    # pR*uR
    subsd %xmm2, %xmm1
    divsd 368(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 416(%rsp)   # Ustar4

    mov $0, %r12
.right_star_loop:
    cmp $5, %r12
    jge .face_next
    mov %r12, %rax
    imul $8, %rax, %rax
    movsd 192(%rsp,%rax), %xmm0   # FR[i]
    movsd 384(%rsp,%rax), %xmm1   # Ustar[i]
    movsd 272(%rsp,%rax), %xmm2   # UR[i]
    subsd %xmm2, %xmm1
    movsd 360(%rsp), %xmm3        # S
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbp,%rax)
    inc %r12
    jmp .right_star_loop

.face_next:
    mov 496(%rsp), %rbx
    inc %rbx
    mov %rbx, 496(%rsp)
    jmp .face_loop

.done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size spark_riemann, .-spark_riemann

.section .rodata
.align 8
.const_half:
    .double 0.5
