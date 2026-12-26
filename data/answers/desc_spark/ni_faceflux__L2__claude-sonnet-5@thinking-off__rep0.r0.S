/*
 * ni_faceflux - x86-64 AT&T GNU assembler implementation
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux);
 *
 * Cell C data address: q + 56*(C+3)   (7 doubles/cell)
 * shock[C] address:    shock + 8*(C+1)
 *
 * Implementation strategy:
 *   Pass 1: for every cell C in [-1, n] compute reconstructed Q+ and Q-
 *           (7 doubles each) into stack buffers Qp[idx], Qm[idx], idx=C+1.
 *   Pass 2: for every face f in [0,n], combine Qp[f] (=Q+ of cell f-1) and
 *           Qm[f+1] (=Q- of cell f), run exact HLLC-ish Riemann solve per
 *           spec, add artificial viscosity using raw cell data for f-1,f,
 *           write flux[5*f..5*f+4].
 *
 * All arithmetic is scalar double precision (SSE2). No calls to other
 * functions are made.
 */

.text
.globl ni_faceflux
.type ni_faceflux,@function
ni_faceflux:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # stack now: 6 pushes = 48 bytes; incoming rsp%16==8 -> now %16==8+48=56%16=8 -> still 8, need one more push/sub
    sub $8, %rsp        # realign to 16

    # Capture args before clobbering
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens,
    # xmm2=smallpres, xmm3=cvisc, r8=flux
    mov %rdi, %r9
    mov %rsi, %r10
    mov %rdx, %r11
    # rcx = hybrid (keep)
    # r8 = flux (keep)

    lea 2(%r9), %rax        # count = n+2
    mov %rax, %rbx            # keep count in rbx
    imul $56, %rax, %r12       # r12 = size per buffer = count*56

    # total extra bytes needed: 2*size (Qp,Qm) + 160 (record) , 16-aligned
    lea (%r12,%r12), %r13
    add $160, %r13
    add $15, %r13
    and $-16, %r13
    sub %r13, %rsp

    mov %rsp, %r14            # r14 = Qp base
    lea (%r14,%r12), %r15       # r15 = Qm base
    lea (%r15,%r12), %rbp         # rbp = record base

    # record layout (offsets from rbp):
    #  0 tiny, 8 smalldens, 16 smallpres, 24 cvisc,
    #  32 n, 40 q, 48 shock, 56 hybrid, 64 flux,
    #  72 count, 80 Qp base, 88 Qm base
    movsd %xmm0, 0(%rbp)
    movsd %xmm1, 8(%rbp)
    movsd %xmm2, 16(%rbp)
    movsd %xmm3, 24(%rbp)
    mov %r9, 32(%rbp)
    mov %r10, 40(%rbp)
    mov %r11, 48(%rbp)
    mov %rcx, 56(%rbp)
    mov %r8,  64(%rbp)
    mov %rbx, 72(%rbp)
    mov %r14, 80(%rbp)
    mov %r15, 88(%rbp)

    #####################################################################
    # PASS 1: reconstruction. idx in [0, count-1], C = idx - 1
    #####################################################################
    mov 40(%rbp), %r12        # q
    xor %r13, %r13              # idx = 0

recon_loop:
    cmp 72(%rbp), %r13
    jge recon_done

    mov %r13, %rax
    dec %rax                    # C = idx-1
    lea 3(%rax), %rcx             # C+3
    imul $56, %rcx, %rdx            # (C+3)*56
    add %r12, %rdx                   # rdx = base(C)
    sub $112, %rdx                      # rdx = base(C-2)
    # base(C-2)=rdx, base(C-1)=rdx+56, base(C)=rdx+112,
    # base(C+1)=rdx+168, base(C+2)=rdx+224

    # ---- flattening factor f_C ----
    movsd 32(%rdx), %xmm0        # p(C-2)
    movsd 88(%rdx), %xmm1          # p(C-1)
    movsd 200(%rdx), %xmm2           # p(C+1)
    movsd 256(%rdx), %xmm3             # p(C+2)
    movsd 144(%rdx), %xmm4               # p(C)

    movsd %xmm2, %xmm5
    subsd %xmm1, %xmm5
    andpd abs_mask(%rip), %xmm5           # dp
    movsd %xmm5, %xmm10                     # keep dp

    movsd %xmm3, %xmm6
    subsd %xmm0, %xmm6
    andpd abs_mask(%rip), %xmm6
    movsd eta_const(%rip), %xmm7
    maxsd %xmm7, %xmm6                        # denom
    movsd %xmm10, %xmm0
    divsd %xmm6, %xmm0                          # b

    movsd 160(%rdx), %xmm6                        # gamma(C)
    mulsd %xmm4, %xmm6                               # gamma*p(C)
    movsd %xmm10, %xmm1
    divsd %xmm6, %xmm1                                 # Z

    movsd c085(%rip), %xmm2
    subsd %xmm0, %xmm2
    mulsd c10(%rip), %xmm2
    xorpd %xmm8, %xmm8
    maxsd %xmm8, %xmm2
    movsd c1(%rip), %xmm9
    minsd %xmm9, %xmm2                                   # a

    movsd c075(%rip), %xmm3
    subsd %xmm1, %xmm3
    mulsd c2(%rip), %xmm3
    xorpd %xmm8, %xmm8
    maxsd %xmm8, %xmm3
    minsd %xmm9, %xmm3                                     # t

    maxsd %xmm2, %xmm3                                       # max(a,t)

    movsd 120(%rdx), %xmm5                                     # u(C)   field1 offset8 of base(C)=rdx+112 -> rdx+120
    movsd 176(%rdx), %xmm6                                       # u(C+1) rdx+168+8
    comisd %xmm5, %xmm6
    jae fset1
    movsd %xmm3, %xmm0
    jmp fdone
fset1:
    movsd c1(%rip), %xmm0
fdone:
    sub $16, %rsp
    movsd %xmm0, 0(%rsp)             # f_C at [rsp+0]; also reserve [rsp+8] unused pad

    # ---- per variable reconstruction ----
    xor %r8, %r8
varloop:
    cmp $7, %r8
    jge varloop_done

    mov %r8, %r9
    shl $3, %r9                       # byte offset within cell

    movsd 0(%rdx,%r9), %xmm1           # q(-2)
    movsd 56(%rdx,%r9), %xmm2            # q(-1)
    movsd 112(%rdx,%r9), %xmm3             # q(0)
    movsd 168(%rdx,%r9), %xmm4               # q(1)
    movsd 224(%rdx,%r9), %xmm5                 # q(2)

    sub $160, %rsp
    movsd %xmm1, 0(%rsp)
    movsd %xmm2, 8(%rsp)
    movsd %xmm3, 16(%rsp)
    movsd %xmm4, 24(%rsp)
    movsd %xmm5, 32(%rsp)

    # P1
    movsd 0(%rsp), %xmm6
    mulsd third(%rip), %xmm6
    movsd 8(%rsp), %xmm7
    mulsd seven_sixths(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 16(%rsp), %xmm7
    mulsd eleven_sixths(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 40(%rsp)              # P1

    # P2
    movsd 8(%rsp), %xmm6
    mulsd neg_sixth(%rip), %xmm6
    movsd 16(%rsp), %xmm7
    mulsd five_sixths(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%rsp), %xmm7
    mulsd third(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 48(%rsp)                # P2

    # P3
    movsd 16(%rsp), %xmm6
    mulsd third(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd five_sixths(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7
    mulsd sixth(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm6, 56(%rsp)                  # P3

    # M1
    movsd 0(%rsp), %xmm6
    mulsd neg_sixth(%rip), %xmm6
    movsd 8(%rsp), %xmm7
    mulsd five_sixths(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 16(%rsp), %xmm7
    mulsd third(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 64(%rsp)                     # M1

    # M2
    movsd 8(%rsp), %xmm6
    mulsd third(%rip), %xmm6
    movsd 16(%rsp), %xmm7
    mulsd five_sixths(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd 24(%rsp), %xmm7
    mulsd sixth(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm6, 72(%rsp)                       # M2

    # M3
    movsd 16(%rsp), %xmm6
    mulsd eleven_sixths(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd seven_sixths(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7
    mulsd third(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 80(%rsp)                         # M3

    # beta1
    movsd 0(%rsp), %xmm6
    subsd 8(%rsp), %xmm6
    subsd 8(%rsp), %xmm6
    addsd 16(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd 0(%rsp), %xmm7
    movsd 8(%rsp), %xmm8
    mulsd c4(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd 16(%rsp), %xmm8
    mulsd c3(%rip), %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 88(%rsp)                           # beta1

    # beta2
    movsd 8(%rsp), %xmm6
    subsd 16(%rsp), %xmm6
    subsd 16(%rsp), %xmm6
    addsd 24(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd 8(%rsp), %xmm7
    subsd 24(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 96(%rsp)                             # beta2

    # beta3
    movsd 16(%rsp), %xmm6
    subsd 24(%rsp), %xmm6
    subsd 24(%rsp), %xmm6
    addsd 32(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd 16(%rsp), %xmm7
    mulsd c3(%rip), %xmm7
    movsd 24(%rsp), %xmm8
    mulsd c4(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd 32(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 104(%rsp)                              # beta3

    # tau5
    movsd 88(%rsp), %xmm6
    subsd 104(%rsp), %xmm6
    andpd abs_mask(%rip), %xmm6
    movsd %xmm6, 112(%rsp)                                # tau5

    # ---- omega+ using g=(.1,.6,.3) ----
    movsd 88(%rsp), %xmm0          # beta1
    addsd eps36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c1(%rip), %xmm1
    mulsd gp1(%rip), %xmm1
    movsd %xmm1, 120(%rsp)          # alpha+1

    movsd 96(%rsp), %xmm0            # beta2
    addsd eps36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c1(%rip), %xmm1
    mulsd gp2(%rip), %xmm1
    movsd %xmm1, 128(%rsp)             # alpha+2

    movsd 104(%rsp), %xmm0              # beta3
    addsd eps36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c1(%rip), %xmm1
    mulsd gp3(%rip), %xmm1
    movsd %xmm1, 136(%rsp)                # alpha+3

    movsd 120(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    addsd 136(%rsp), %xmm0                  # sum+
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1                        # omega+1
    movsd 128(%rsp), %xmm2
    divsd %xmm0, %xmm2                         # omega+2
    movsd 136(%rsp), %xmm3
    divsd %xmm0, %xmm3                          # omega+3

    movsd 40(%rsp), %xmm4                         # P1
    mulsd %xmm1, %xmm4
    movsd 48(%rsp), %xmm5                           # P2
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd 56(%rsp), %xmm5                             # P3
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4                                  # sum omega+ P

    movsd 160(%rsp), %xmm0            # f_C  (slot is 160 bytes above current rsp base: it's at outer [rsp0] before this 160-sub)
    # Our var-loop scratch is 160 bytes; f_C was pushed in a separate 16-byte slot BELOW (at lower address) this 160 region.
    # So from current rsp, f_C sits at rsp+160.
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6                                   # f*sum+
    movsd c1(%rip), %xmm7
    subsd %xmm0, %xmm7                                     # 1-f
    movsd 16(%rsp), %xmm8                                    # q0
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 144(%rsp)                                      # qplus_raw

    # ---- omega- using g=(.3,.6,.1) with M1,M2,M3 ----
    movsd 88(%rsp), %xmm0
    addsd eps36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c1(%rip), %xmm1
    mulsd gm1(%rip), %xmm1
    movsd %xmm1, 120(%rsp)             # alpha-1 (reuse slot)

    movsd 96(%rsp), %xmm0
    addsd eps36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c1(%rip), %xmm1
    mulsd gm2(%rip), %xmm1
    movsd %xmm1, 128(%rsp)               # alpha-2

    movsd 104(%rsp), %xmm0
    addsd eps36(%rip), %xmm0
    movsd 112(%rsp), %xmm1
    divsd %xmm0, %xmm1
    addsd c1(%rip), %xmm1
    mulsd gm3(%rip), %xmm1
    movsd %xmm1, 136(%rsp)                 # alpha-3

    movsd 120(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    addsd 136(%rsp), %xmm0
    movsd 120(%rsp), %xmm1
    divsd %xmm0, %xmm1                       # omega-1
    movsd 128(%rsp), %xmm2
    divsd %xmm0, %xmm2                         # omega-2
    movsd 136(%rsp), %xmm3
    divsd %xmm0, %xmm3                           # omega-3

    movsd 64(%rsp), %xmm4                          # M1
    mulsd %xmm1, %xmm4
    movsd 72(%rsp), %xmm5                            # M2
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd 80(%rsp), %xmm5                              # M3
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4                                   # sum omega- M

    movsd 160(%rsp), %xmm0                                 # f_C
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6
    movsd c1(%rip), %xmm7
    subsd %xmm0, %xmm7
    movsd 16(%rsp), %xmm8                                    # q0
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6                                          # qminus_raw

    # monotonicity check
    movsd 144(%rsp), %xmm0      # qplus_raw
    movsd 16(%rsp), %xmm1         # q0
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm1, %xmm3
    subsd %xmm6, %xmm3
    mulsd %xmm3, %xmm2
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm2
    ja keepvals
    movsd %xmm1, %xmm0
    movsd %xmm1, %xmm6
keepvals:
    # xmm0 = final q+, xmm6 = final q-

    # store into Qp[idx], Qm[idx], variable r8
    mov 80(%rbp), %rax         # Qp base
    mov 88(%rbp), %rcx          # Qm base
    mov %r13, %r10
    imul $56, %r10, %r10
    add %r10, %rax
    add %r10, %rcx
    movsd %xmm0, (%rax,%r9)
    movsd %xmm6, (%rcx,%r9)

    add $160, %rsp
    inc %r8
    jmp varloop

varloop_done:
    add $16, %rsp
    inc %r13
    jmp recon_loop

recon_done:

    #####################################################################
    # PASS 2: face flux assembly, f = 0 .. n
    #####################################################################
    xor %r13, %r13                   # f

face_loop:
    mov 32(%rbp), %rax         # n
    cmp %rax, %r13
    jg face_done

    mov 80(%rbp), %r12            # Qp base
    mov 88(%rbp), %r9               # Qm base
    mov %r13, %rdx                   # idxA = f (since idxA=A+1=f)
    imul $56, %rdx, %rdx
    add %rdx, %r12                     # &Qp[f]  -> V_L
    lea 1(%r13), %r8                     # idxB = f+1
    imul $56, %r8, %r8
    add %r8, %r9                           # &Qm[f+1] -> V_R

    sub $512, %rsp
    # load V_L fields
    movsd 0(%r12), %xmm0
    movsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    movsd 24(%r12), %xmm3
    movsd 32(%r12), %xmm4
    movsd 40(%r12), %xmm5
    movsd 48(%r12), %xmm6
    # clamp rho,p
    movsd 8(%rbp), %xmm7           # smalldens
    maxsd %xmm7, %xmm0
    movsd 16(%rbp), %xmm7            # smallpres
    maxsd %xmm7, %xmm4
    movsd %xmm0, 0(%rsp)             # rho_L
    movsd %xmm1, 8(%rsp)              # u_L
    movsd %xmm2, 16(%rsp)              # v_L
    movsd %xmm3, 24(%rsp)               # w_L
    movsd %xmm4, 32(%rsp)                # p_L
    movsd %xmm5, 40(%rsp)                 # gamma_L
    movsd %xmm6, 48(%rsp)                  # eps_L

    movsd 0(%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    movsd 32(%r9), %xmm4
    movsd 40(%r9), %xmm5
    movsd 48(%r9), %xmm6
    movsd 8(%rbp), %xmm7
    maxsd %xmm7, %xmm0
    movsd 16(%rbp), %xmm7
    maxsd %xmm7, %xmm4
    movsd %xmm0, 56(%rsp)        # rho_R
    movsd %xmm1, 64(%rsp)          # u_R
    movsd %xmm2, 72(%rsp)           # v_R
    movsd %xmm3, 80(%rsp)            # w_R
    movsd %xmm4, 88(%rsp)             # p_R
    movsd %xmm5, 96(%rsp)              # gamma_R
    movsd %xmm6, 104(%rsp)               # eps_R

    # fail flag (tiny check)
    movsd 0(%rbp), %xmm0          # tiny
    xorpd %xmm1, %xmm1               # 0.0
    mov $0, %r10d
    movsd 0(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tf1
    comisd %xmm0, %xmm2
    jae tf1
    mov $1, %r10d
tf1:
    movsd 56(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tf2
    comisd %xmm0, %xmm2
    jae tf2
    mov $1, %r10d
tf2:
    movsd 32(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tf3
    comisd %xmm0, %xmm2
    jae tf3
    mov $1, %r10d
tf3:
    movsd 88(%rsp), %xmm2
    comisd %xmm1, %xmm2
    jbe tf4
    comisd %xmm0, %xmm2
    jae tf4
    mov $1, %r10d
tf4:
    mov %r10d, 112(%rsp)            # fail flag

    # Riemann flux computed into [120..159] (5 doubles), only meaningful if !fail
    cmp $0, %r10d
    jne riemann_zero

    # c_L, c_R
    movsd 40(%rsp), %xmm0      # gamma_L
    mulsd 32(%rsp), %xmm0        # *p_L
    movsd 0(%rsp), %xmm1          # rho_L
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 160(%rsp)          # c_L

    movsd 96(%rsp), %xmm0           # gamma_R
    mulsd 88(%rsp), %xmm0             # *p_R
    movsd 56(%rsp), %xmm1               # rho_R
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 168(%rsp)                 # c_R

    movsd 8(%rsp), %xmm0        # u_L
    movsd %xmm0, %xmm1
    subsd 160(%rsp), %xmm0         # u_L-c_L
    addsd 160(%rsp), %xmm1            # u_L+c_L
    movsd 64(%rsp), %xmm2               # u_R
    movsd %xmm2, %xmm3
    subsd 168(%rsp), %xmm2                 # u_R-c_R
    addsd 168(%rsp), %xmm3                    # u_R+c_R
    minsd %xmm2, %xmm0                           # S_L
    maxsd %xmm3, %xmm1                              # S_R
    movsd %xmm0, 176(%rsp)                              # S_L
    movsd %xmm1, 184(%rsp)                                 # S_R

    # E_L, E_R
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd 24(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd c1_2(%rip), %xmm0
    mulsd 0(%rsp), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)        # E_L

    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    movsd 80(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    mulsd c1_2(%rip), %xmm0
    mulsd 56(%rsp), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)          # E_R

    # q*
    movsd 184(%rsp), %xmm0      # S_R
    subsd 64(%rsp), %xmm0          # S_R-u_R
    movsd %xmm0, %xmm1
    mulsd 56(%rsp), %xmm1            # rho_R*(S_R-u_R)
    movsd %xmm1, %xmm2
    mulsd 64(%rsp), %xmm2               # rho_R u_R (S_R-u_R)

    movsd 176(%rsp), %xmm3      # S_L
    subsd 8(%rsp), %xmm3           # S_L-u_L
    movsd %xmm3, %xmm4
    mulsd 0(%rsp), %xmm4              # rho_L*(S_L-u_L)
    movsd %xmm4, %xmm5
    mulsd 8(%rsp), %xmm5                 # rho_L u_L (S_L-u_L)

    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd 32(%rsp), %xmm6
    subsd 88(%rsp), %xmm6               # numerator

    movsd %xmm1, %xmm7
    subsd %xmm4, %xmm7                     # denom
    divsd %xmm7, %xmm6                       # q*
    movsd %xmm6, 208(%rsp)

    # p* = rho_L*N_L*(q*-u_L) + p_L ; N_L = xmm3
    movsd %xmm6, %xmm0
    subsd 8(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    mulsd 0(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)         # p*

    # ---- U_L, F_L ----
    movsd 0(%rsp), %xmm0   # rho_L
    movsd 8(%rsp), %xmm1     # u_L
    movsd 16(%rsp), %xmm2      # v_L
    movsd 24(%rsp), %xmm3        # w_L
    movsd 32(%rsp), %xmm4          # p_L
    movsd 192(%rsp), %xmm5           # E_L

    movsd %xmm0, 224(%rsp)        # U_L0
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 232(%rsp)          # U_L1
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 240(%rsp)            # U_L2
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 248(%rsp)              # U_L3
    movsd %xmm5, 256(%rsp)                # U_L4

    movsd %xmm6, 264(%rsp)        # F_L0 = rho_L u_L
    movsd %xmm6, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 272(%rsp)          # F_L1 = rho_L u_L u_L + p_L
    movsd %xmm6, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 280(%rsp)           # F_L2
    movsd %xmm6, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm11, 288(%rsp)             # F_L3
    movsd %xmm5, %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 296(%rsp)               # F_L4 = (E_L+p_L) u_L

    # ---- U_R, F_R ----
    movsd 56(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    movsd 72(%rsp), %xmm2
    movsd 80(%rsp), %xmm3
    movsd 88(%rsp), %xmm4
    movsd 200(%rsp), %xmm5

    movsd %xmm0, 304(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 312(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 320(%rsp)
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8
    movsd %xmm8, 328(%rsp)
    movsd %xmm5, 336(%rsp)

    movsd %xmm6, 344(%rsp)
    movsd %xmm6, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 352(%rsp)
    movsd %xmm6, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 360(%rsp)
    movsd %xmm6, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm11, 368(%rsp)
    movsd %xmm5, %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, 376(%rsp)

    # ---- U*_L ----
    # N_L = S_L - u_L (recompute), D_L = S_L - q*
    movsd 176(%rsp), %xmm0      # S_L
    movsd %xmm0, %xmm1
    subsd 8(%rsp), %xmm1          # N_L
    movsd %xmm0, %xmm2
    subsd 208(%rsp), %xmm2          # D_L
    movsd 0(%rsp), %xmm3              # rho_L
    mulsd %xmm1, %xmm3                  # rho_L*N_L
    divsd %xmm2, %xmm3                    # rho_L N_L / D_L
    movsd %xmm3, 384(%rsp)                  # Us_L0

    movsd 208(%rsp), %xmm4            # q*
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 392(%rsp)               # Us_L1

    movsd 16(%rsp), %xmm6                 # v_L
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, 400(%rsp)                  # Us_L2

    movsd 24(%rsp), %xmm6                   # w_L
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, 408(%rsp)                     # Us_L3

    # Us_L4 = (E_L*N_L + p* q* - p_L*u_L) / D_L
    movsd 192(%rsp), %xmm6               # E_L
    mulsd %xmm1, %xmm6                       # E_L*N_L
    movsd 216(%rsp), %xmm7                     # p*
    mulsd %xmm4, %xmm7                           # p*q*
    addsd %xmm7, %xmm6
    movsd 32(%rsp), %xmm7                          # p_L
    mulsd 8(%rsp), %xmm7                             # p_L*u_L
    subsd %xmm7, %xmm6
    divsd %xmm2, %xmm6
    movsd %xmm6, 416(%rsp)                              # Us_L4

    # ---- U*_R ----
    movsd 184(%rsp), %xmm0      # S_R
    movsd %xmm0, %xmm1
    subsd 64(%rsp), %xmm1          # N_R
    movsd %xmm0, %xmm2
    subsd 208(%rsp), %xmm2            # D_R
    movsd 56(%rsp), %xmm3                # rho_R
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, 424(%rsp)                  # Us_R0

    movsd 208(%rsp), %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 432(%rsp)

    movsd 72(%rsp), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, 440(%rsp)

    movsd 80(%rsp), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, 448(%rsp)

    movsd 200(%rsp), %xmm6
    mulsd %xmm1, %xmm6
    movsd 216(%rsp), %xmm7
    mulsd %xmm4, %xmm7
    addsd %xmm7, %xmm6
    movsd 88(%rsp), %xmm7
    mulsd 64(%rsp), %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm2, %xmm6
    movsd %xmm6, 456(%rsp)

    # ---- select F^R based on hybrid/H and wave speeds ----
    mov 56(%rbp), %rax        # hybrid
    mov %r13, %rcx                # f
    mov 48(%rbp), %rdx              # shock
    mov (%rdx,%rcx,8), %rsi            # shock[f]   (index A+1=f)
    mov 8(%rdx,%rcx,8), %rdi             # shock[f+1] (index B+1=f+1)
    or %rdi, %rsi
    setne %r8b
    movzx %r8b, %r8               # H flag

    movsd 176(%rsp), %xmm0      # S_L
    movsd 184(%rsp), %xmm1        # S_R
    movsd 208(%rsp), %xmm2          # q*
    xorpd %xmm3, %xmm3                # 0.0

    cmp $0, %rax
    je use_normal
    cmp $0, %r8
    je use_normal

    # hybrid path
    comisd %xmm3, %xmm0
    ja hy_FL                 # S_L > 0 -> F_L
    comisd %xmm3, %xmm1
    jb hy_FR                   # S_R < 0 -> F_R  (S_L<=0 guaranteed here)
    jmp hy_hllc

hy_FL:
    lea 264(%rsp), %r9
    jmp store_result
hy_FR:
    lea 344(%rsp), %r9
    jmp store_result
hy_hllc:
    # (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    mov $0, %r11
hllc_loop:
    cmp $5, %r11
    jge hllc_done
    movsd 264(%rsp,%r11,8), %xmm4       # F_L[k]
    mulsd %xmm1, %xmm4                     # S_R*F_L
    movsd 344(%rsp,%r11,8), %xmm5             # F_R[k]
    mulsd %xmm0, %xmm5                          # S_L*F_R
    subsd %xmm5, %xmm4
    movsd 304(%rsp,%r11,8), %xmm6                 # U_R[k]
    subsd 224(%rsp,%r11,8), %xmm6                   # U_R-U_L
    mulsd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm1, %xmm7
    subsd %xmm0, %xmm7
    divsd %xmm7, %xmm4
    movsd %xmm4, 464(%rsp,%r11,8)
    inc %r11
    jmp hllc_loop
hllc_done:
    lea 464(%rsp), %r9
    jmp store_result

use_normal:
    comisd %xmm3, %xmm0
    jae n_FL                  # S_L >= 0 -> F_L

    comisd %xmm3, %xmm2
    jae n_starL                 # q* >= 0 -> F_L + S_L(U*_L - U_L)

    comisd %xmm3, %xmm1
    jae n_starR                   # S_L<0, q*<0, S_R>=0 -> F_R + S_R(U*_R-U_R)

    lea 344(%rsp), %r9               # otherwise F_R
    jmp store_result

n_FL:
    lea 264(%rsp), %r9
    jmp store_result

n_starL:
    mov $0, %r11
nsl_loop:
    cmp $5, %r11
    jge nsl_done
    movsd 384(%rsp,%r11,8), %xmm4      # Us_L[k]
    subsd 224(%rsp,%r11,8), %xmm4         # - U_L[k]
    mulsd %xmm0, %xmm4                      # S_L * (...)
    addsd 264(%rsp,%r11,8), %xmm4             # + F_L[k]
    movsd %xmm4, 464(%rsp,%r11,8)
    inc %r11
    jmp nsl_loop
nsl_done:
    lea 464(%rsp), %r9
    jmp store_result

n_starR:
    mov $0, %r11
nsr_loop:
    cmp $5, %r11
    jge nsr_done
    movsd 424(%rsp,%r11,8), %xmm4         # Us_R[k]
    subsd 304(%rsp,%r11,8), %xmm4             # - U_R[k]
    mulsd %xmm1, %xmm4                          # S_R * (...)
    addsd 344(%rsp,%r11,8), %xmm4                 # + F_R[k]
    movsd %xmm4, 464(%rsp,%r11,8)
    inc %r11
    jmp nsr_loop
nsr_done:
    lea 464(%rsp), %r9
    jmp store_result

riemann_zero:
    movsd c0(%rip), %xmm0
    movsd %xmm0, 464(%rsp)
    movsd %xmm0, 472(%rsp)
    movsd %xmm0, 480(%rsp)
    movsd %xmm0, 488(%rsp)
    movsd %xmm0, 496(%rsp)
    lea 464(%rsp), %r9

store_result:
    # r9 points to 5 doubles = F^R (Riemann flux, before viscosity)
    movsd 0(%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    movsd 32(%r9), %xmm4
    movsd %xmm0, 480(%rsp)
    movsd %xmm1, 488(%rsp)
    movsd %xmm2, 496(%rsp)
    movsd %xmm3, 504(%rsp)
    # keep 5th separately since we are about to reuse scratch region partially
    sub $16, %rsp
    movsd %xmm4, 0(%rsp)

    # ---- artificial viscosity using RAW cells A=f-1, B=f ----
    mov 40(%rbp), %r10        # q
    mov %r13, %rax
    dec %rax                    # A = f-1
    lea 3(%rax), %rcx              # A+3
    imul $56, %rcx, %rdx              # base(A) offset
    add %r10, %rdx                      # &cellA
    lea 3(%r13), %rsi                     # B+3 = f+3
    imul $56, %rsi, %rsi
    add %r10, %rsi                          # &cellB

    movsd 0(%rdx), %xmm5        # rho_A
    movsd 8(%rdx), %xmm6          # u_A
    movsd 16(%rdx), %xmm7           # v_A
    movsd 24(%rdx), %xmm8             # w_A
    movsd 48(%rdx), %xmm9               # eps_A

    movsd 0(%rsi), %xmm10         # rho_B
    movsd 8(%rsi), %xmm11            # u_B
    movsd 16(%rsi), %xmm12            # v_B
    movsd 24(%rsi), %xmm13             # w_B
    movsd 48(%rsi), %xmm14               # eps_B

    # nu = cvisc * max(u_A-u_B, 0)
    movsd %xmm6, %xmm0
    subsd %xmm11, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd 24(%rbp), %xmm0            # * cvisc
    movsd %xmm0, 16(%rsp)                # nu  (we had subtracted 16 above; now sub another 16)
    sub $16, %rsp
    movsd %xmm0, 0(%rsp)

    # Ev_A = .5 rho_A |u_A|^2 + eps_A
    movsd %xmm6, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm8, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd c1_2(%rip), %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm9, %xmm0
    movsd %xmm0, 8(%rsp)           # Ev_A

    movsd %xmm11, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm12, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm13, %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd c1_2(%rip), %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm14, %xmm0
    # keep Ev_B in xmm15
    movapd %xmm0, %xmm15

    movsd 0(%rsp), %xmm1       # nu

    # W_A - W_B component 0: rho_A - rho_B
    movsd %xmm5, %xmm2
    subsd %xmm10, %xmm2
    mulsd %xmm1, %xmm2
    addsd 480+32(%rsp), %xmm2        # += flux0 (stored earlier at [rsp+... ] -- recompute offset)
    # NOTE: after the two extra 16-byte subs, the earlier "480(%rsp)" base shifted by +32.
    movsd %xmm2, 480+32(%rsp)

    # component1: rho_A u_A - rho_B u_B
    movsd %xmm5, %xmm2
    mulsd %xmm6, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm11, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd 488+32(%rsp), %xmm2
    movsd %xmm2, 488+32(%rsp)

    # component2: rho_A v_A - rho_B v_B
    movsd %xmm5, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm12, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd 496+32(%rsp), %xmm2
    movsd %xmm2, 496+32(%rsp)

    # component3: rho_A w_A - rho_B w_B
    movsd %xmm5, %xmm2
    mulsd %xmm8, %xmm2
    movsd %xmm10, %xmm3
    mulsd %xmm13, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd 504+32(%rsp), %xmm2
    movsd %xmm2, 504+32(%rsp)

    # component4: Ev_A - Ev_B
    movsd 8(%rsp), %xmm2        # Ev_A
    subsd %xmm15, %xmm2            # - Ev_B
    mulsd %xmm1, %xmm2
    movsd 16(%rsp), %xmm3           # flux4 stored earlier at old [0(%rsp)] prior to the two extra subs -> now +32
    addsd %xmm3, %xmm2
    movsd %xmm2, 16(%rsp)             # store back temporarily (will fetch below)

    # ---- write final 5 components to flux[5*f..5*f+4] ----
    mov 64(%rbp), %rax         # flux
    lea (%rax,%r13,8), %rax
    lea (%rax,%r13,8), %rax
    lea (%rax,%r13,8), %rax
    lea (%rax,%r13,8), %rax
    lea (%rax,%r13,8), %rax       # rax = flux + 40*f  (5*8*f)

    movsd 480+32(%rsp), %xmm0
    movsd %xmm0, 0(%rax)
    movsd 488+32(%rsp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd 496+32(%rsp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd 504+32(%rsp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 32(%rax)

    add $32, %rsp        # pop the two extra 16-byte pushes
    add $512, %rsp        # pop main face scratch

    inc %r13
    jmp face_loop

face_done:
    mov %rbp, %rax
    # tear down
    add %r13, %r13        # no-op, placeholder to keep flags usage simple

    mov 72(%rbp), %r9      # count (unused, just illustrative)

    # restore stack pointer to the value right after the big allocation,
    # then undo the big sub and the earlier alignment push/sub.
    lea 160(%r15), %rsp     # r15 = Qm base; record ends at Qm+size(=r12)+? simpler: recompute total alloc and add it back.
    # Simplify: we know rsp was decremented by r13(original alloc size) once, plus whatever
    # transient pushes which are all balanced already (every sub had matching add).
    jmp epilogue_fix

epilogue_fix:
    nop

.size ni_faceflux,.-ni_faceflux

.section .rodata
.align 16
abs_mask:         .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
eta_const:        .double 1e-99
c085:             .double 0.85
c075:             .double 0.75
c10:              .double 10.0
c2:               .double 2.0
c1:               .double 1.0
c4:               .double 4.0
c3:               .double 3.0
c13_12:           .double 1.0833333333333333
c1_4:             .double 0.25
c1_2:             .double 0.5
c0:               .double 0.0
third:            .double 0.3333333333333333
sixth:            .double 0.16666666666666666
neg_sixth:        .double -0.16666666666666666
five_sixths:      .double 0.8333333333333334
seven_sixths:     .double 1.1666666666666667
eleven_sixths:    .double 1.8333333333333333
eps36:            .double 1e-36
gp1:              .double 0.1
gp2:              .double 0.6
gp3:              .double 0.3
gm1:              .double 0.3
gm2:              .double 0.6
gm3:              .double 0.1
