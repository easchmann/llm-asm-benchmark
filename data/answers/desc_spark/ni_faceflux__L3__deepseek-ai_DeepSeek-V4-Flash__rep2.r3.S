.text
.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    # Save args
    movq  %rdi, %r15        # n
    movq  %rsi, %r14        # q
    movq  %rdx, %rbx        # shock
    movl  %ecx, %r13d       # hybrid
    movsd %xmm0, %xmm8      # tiny
    movsd %xmm1, %xmm9      # smalldens
    movsd %xmm2, %xmm10     # smallpres
    movsd %xmm3, %xmm11     # cvisc
    movq  %r8, %r12         # flux

    # n+2 in r9
    leaq 2(%r15), %r9

    # Allocate (n+2)*120 bytes
    movq  %r9, %rax
    imulq $120, %rax
    subq  %rax, %rsp
    movq  %rsp, %r8         # coeff pointer (n+2 doubles)
    # right states: r8 + (n+2)*8
    movq  %r9, %rax
    shlq  $3, %rax
    leaq  (%r8,%rax), %r10  # right states (n+2)*7 doubles
    # left states: r10 + (n+2)*56
    movq  %r9, %rax
    imulq $56, %rax
    leaq  (%r10,%rax), %r11 # left states

    # ================= STEP 1: Flattening =================
    # Loop c = -1 .. n
    movq  $-1, %rax
.Lflat_loop:
    cmpq  %r15, %rax
    jg    .Lflat_done

    movq  %rax, %rcx
    addq  $3, %rcx          # ci = c+3

    # p(c+1)
    leaq  1(%rcx), %rdx
    imulq $7, %rdx
    addq  $4, %rdx
    movsd (%r14,%rdx,8), %xmm0
    # p(c-1)
    leaq  -1(%rcx), %rdx
    imulq $7, %rdx
    addq  $4, %rdx
    movsd (%r14,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0
    movsd %xmm0, %xmm12     # d

    # |p(c+2)-p(c-2)|
    leaq  2(%rcx), %rdx
    imulq $7, %rdx
    addq  $4, %rdx
    movsd (%r14,%rdx,8), %xmm0
    leaq  -2(%rcx), %rdx
    imulq $7, %rdx
    addq  $4, %rdx
    movsd (%r14,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0
    maxsd .L1e99(%rip), %xmm0
    movapd %xmm12, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm13     # b

    # gamma * p(c)
    movq  %rcx, %rdx
    imulq $7, %rdx
    movsd 32(%r14,%rdx,8), %xmm0
    movsd 40(%r14,%rdx,8), %xmm1
    mulsd %xmm1, %xmm0
    movapd %xmm12, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm14     # z

    # u(c+1) and u(c)
    movq  %rcx, %rdx
    imulq $7, %rdx
    movsd 8(%r14,%rdx,8), %xmm0   # u(c)
    leaq  1(%rcx), %rdx
    imulq $7, %rdx
    movsd 8(%r14,%rdx,8), %xmm1   # u(c+1)
    ucomisd %xmm0, %xmm1
    jae   .Lflat_coeff1

    # compute coefficient
    movsd .Lp85(%rip), %xmm0
    subsd %xmm13, %xmm0
    divsd .Lp10(%rip), %xmm0
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm15

    movsd .Lp75(%rip), %xmm0
    subsd %xmm14, %xmm0
    divsd .Lp50(%rip), %xmm0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0

    maxsd %xmm15, %xmm0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm15
    jmp .Lflat_store

.Lflat_coeff1:
    movsd .Lone(%rip), %xmm15

.Lflat_store:
    leaq  1(%rax), %rdx
    movsd %xmm15, (%r8,%rdx,8)

    incq  %rax
    jmp .Lflat_loop
.Lflat_done:

    # ================= STEP 2: Reconstruction =================
    # Loop c = -1 .. n
    movq  $-1, %rax
.Lrecon_cell:
    cmpq  %r15, %rax
    jg    .Lrecon_done

    # coeff for cell
    leaq  1(%rax), %rdx
    movsd (%r8,%rdx,8), %xmm14    # coeff

    # base offset 7*(c+3)
    leaq  3(%rax), %rdx
    imulq $7, %rdx                 # rdx = 7*(c+3)

    # Loop var v = 0..6
    xorl  %esi, %esi
.Lrecon_var:
    cmpl  $7, %esi
    jge   .Lrecon_var_done

    # Load s0..s4
    movq  %rdx, %rdi
    subq  $14, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm0    # s0
    movq  %rdx, %rdi
    subq  $7, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm1    # s1
    movq  %rdx, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm2    # s2
    movq  %rdx, %rdi
    addq  $7, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm3    # s3
    movq  %rdx, %rdi
    addq  $14, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm4    # s4

    # Save s values in stack for later (because we use xmm regs)
    subq  $80, %rsp
    movsd %xmm0, (%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)

    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movapd %xmm1, %xmm5
    addpd  %xmm5, %xmm5           # 2s1
    movapd %xmm0, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm2, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .L13_12(%rip), %xmm6
    # term2
    movapd %xmm1, %xmm5
    addpd  %xmm5, %xmm5
    addpd  %xmm5, %xmm5           # 4s1
    movapd %xmm0, %xmm13
    subsd  %xmm5, %xmm13
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5           # 3s2
    addsd  %xmm5, %xmm13
    mulsd  %xmm13, %xmm13
    mulsd  .L1_4(%rip), %xmm13
    addsd  %xmm6, %xmm13
    movsd  %xmm13, 40(%rsp)       # save b1

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5           # 2s2
    movapd %xmm1, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm3, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .L13_12(%rip), %xmm6
    movapd %xmm1, %xmm5
    subsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  .L1_4(%rip), %xmm5
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 48(%rsp)        # save b2

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movapd %xmm3, %xmm5
    addsd  %xmm3, %xmm5           # 2s3
    movapd %xmm2, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .L13_12(%rip), %xmm6
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5           # 3s2
    movapd %xmm3, %xmm13
    addsd  %xmm3, %xmm13
    addsd  %xmm3, %xmm13
    addsd  %xmm3, %xmm13          # 4s3
    subsd  %xmm13, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  .L1_4(%rip), %xmm5
    addsd  %xmm6, %xmm5
    movsd  %xmm5, 56(%rsp)        # save b3

    # tau = |b1-b3|
    movsd  40(%rsp), %xmm0
    movsd  56(%rsp), %xmm1
    subsd  %xmm1, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, 64(%rsp)        # save tau

    # c1 = 1 + tau/(b1+1e-36)
    movsd  40(%rsp), %xmm0
    addsd  .L1e36(%rip), %xmm0
    movsd  64(%rsp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, 40(%rsp)        # c1

    # c2
    movsd  48(%rsp), %xmm0
    addsd  .L1e36(%rip), %xmm0
    movsd  64(%rsp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, 48(%rsp)        # c2

    # c3
    movsd  56(%rsp), %xmm0
    addsd  .L1e36(%rip), %xmm0
    movsd  64(%rsp), %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, 56(%rsp)        # c3

    # weights
    movsd  40(%rsp), %xmm0
    mulsd  .L1_10(%rip), %xmm0    # w1 = 0.1*c1
    movsd  48(%rsp), %xmm1
    mulsd  .L6_10(%rip), %xmm1    # w2 = 0.6*c2
    movsd  56(%rsp), %xmm2
    mulsd  .L3_10(%rip), %xmm2    # w3 = 0.3*c3

    movapd %xmm0, %xmm3
    addsd  %xmm1, %xmm3
    addsd  %xmm2, %xmm3           # sum
    divsd  %xmm3, %xmm0
    divsd  %xmm3, %xmm1
    divsd  %xmm3, %xmm2
    # now xmm0=w1, xmm1=w2, xmm2=w3

    # Reload s0..s4
    movsd  (%rsp), %xmm5          # s0
    movsd  8(%rsp), %xmm6         # s1
    movsd  16(%rsp), %xmm7        # s2
    movsd  24(%rsp), %xmm3        # s3
    movsd  32(%rsp), %xmm4        # s4

    # ---------- Right value ----------
    # term1 = (2s0-7s1+11s2)/6
    movapd %xmm5, %xmm10
    addsd  %xmm5, %xmm10          # 2s0
    movapd %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11          # 7s1
    subsd  %xmm11, %xmm10
    movapd %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11          # 11s2
    addsd  %xmm11, %xmm10
    mulsd  .L1_6(%rip), %xmm10
    mulsd  %xmm0, %xmm10          # *w1
    movsd  %xmm10, %xmm15         # accumulator

    # term2 = (-s1+5s2+2s3)/6
    xorps  %xmm10, %xmm10
    subsd  %xmm6, %xmm10          # -s1
    movapd %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11          # 5s2
    addsd  %xmm10, %xmm11
    movapd %xmm3, %xmm10
    addsd  %xmm3, %xmm10          # 2s3
    addsd  %xmm10, %xmm11
    mulsd  .L1_6(%rip), %xmm11
    mulsd  %xmm1, %xmm11          # *w2
    addsd  %xmm11, %xmm15

    # term3 = (2s2+5s3-s4)/6
    movapd %xmm7, %xmm10
    addsd  %xmm7, %xmm10          # 2s2
    movapd %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11          # 5s3
    addsd  %xmm10, %xmm11
    subsd  %xmm4, %xmm11
    mulsd  .L1_6(%rip), %xmm11
    mulsd  %xmm2, %xmm11          # *w3
    addsd  %xmm11, %xmm15         # R

    # mix with coeff
    movapd %xmm14, %xmm10
    mulsd  %xmm15, %xmm10         # coeff*R
    movapd %xmm14, %xmm11
    movapd .Lone(%rip), %xmm12
    subsd  %xmm14, %xmm12         # 1-coeff
    mulsd  %xmm7, %xmm12          # (1-coeff)*s2
    addsd  %xmm10, %xmm12         # R_mixed
    movsd  %xmm12, %xmm15

    # ---------- Left value ----------
    # term1 = (-s0+5s1+2s2)/6
    xorps  %xmm10, %xmm10
    subsd  %xmm5, %xmm10          # -s0
    movapd %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11
    addsd  %xmm6, %xmm11          # 5s1
    addsd  %xmm10, %xmm11
    movapd %xmm7, %xmm10
    addsd  %xmm7, %xmm10          # 2s2
    addsd  %xmm10, %xmm11
    mulsd  .L1_6(%rip), %xmm11
    mulsd  %xmm0, %xmm11          # *w1
    movsd  %xmm11, %xmm12         # accumulator

    # term2 = (2s1+5s2-s3)/6
    movapd %xmm6, %xmm10
    addsd  %xmm6, %xmm10          # 2s1
    movapd %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11
    addsd  %xmm7, %xmm11          # 5s2
    addsd  %xmm10, %xmm11
    subsd  %xmm3, %xmm11
    mulsd  .L1_6(%rip), %xmm11
    mulsd  %xmm1, %xmm11          # *w2
    addsd  %xmm11, %xmm12

    # term3 = (11s2-7s3+2s4)/6
    movapd %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10
    addsd  %xmm7, %xmm10          # 11s2
    movapd %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11
    addsd  %xmm3, %xmm11          # 7s3
    subsd  %xmm11, %xmm10
    movapd %xmm4, %xmm11
    addsd  %xmm4, %xmm11          # 2s4
    addsd  %xmm11, %xmm10
    mulsd  .L1_6(%rip), %xmm10
    mulsd  %xmm2, %xmm10          # *w3
    addsd  %xmm12, %xmm10         # L

    # mix with coeff
    movapd %xmm14, %xmm11
    mulsd  %xmm10, %xmm11         # coeff*L
    movapd .Lone(%rip), %xmm12
    subsd  %xmm14, %xmm12         # 1-coeff
    mulsd  %xmm7, %xmm12          # (1-coeff)*s2
    addsd  %xmm11, %xmm12         # L_mixed
    movsd  %xmm12, %xmm10         # L

    # Monotonicity fix: if (R-s2)*(s2-L) <= 0, both = s2
    movapd %xmm15, %xmm11
    subsd  %xmm7, %xmm11          # R-s2
    movapd %xmm7, %xmm12
    subsd  %xmm10, %xmm12         # s2-L
    mulsd  %xmm11, %xmm12         # (R-s2)*(s2-L)
    xorps  %xmm13, %xmm13
    ucomisd %xmm13, %xmm12
    jbe   .Lset_both

    jmp .Lmin_check
.Lset_both:
    movsd  %xmm7, %xmm10          # L = s2
    movsd  %xmm7, %xmm15          # R = s2

.Lmin_check:
    # density/pressure floor
    cmpl  $0, %esi
    je .Lapply_floor
    cmpl  $4, %esi
    je .Lapply_floor
    jmp .Lstore_states
.Lapply_floor:
    movsd %xmm10, %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, %xmm10
    movsd %xmm15, %xmm0
    maxsd %xmm9, %xmm0
    movsd %xmm0, %xmm15

.Lstore_states:
    # store L in left_states[(c+1)*7+v]
    leaq  1(%rax), %rdi
    imulq $7, %rdi
    addq  %rsi, %rdi
    movsd %xmm10, (%r11,%rdi,8)
    # store R in right_states[(c+1)*7+v]
    leaq  1(%rax), %rdi
    imulq $7, %rdi
    addq  %rsi, %rdi
    movsd %xmm15, (%r10,%rdi,8)

    addq  $80, %rsp
    incq  %rsi
    jmp .Lrecon_var
.Lrecon_var_done:
    incq  %rax
    jmp .Lrecon_cell
.Lrecon_done:

    # ================= STEP 3: Riemann Solver =================
    movq  $0, %rax                # f
.Lriemann:
    cmpq  %r15, %rax
    jg    .Lriemann_done

    # left state = right_states[f*7]  (cell f-1)
    movq  %rax, %rcx
    imulq $7, %rcx
    leaq  (%r10,%rcx,8), %rdi     # left state
    # right state = left_states[(f+1)*7] (cell f)
    leaq  1(%rax), %rdx
    imulq $7, %rdx
    leaq  (%r11,%rdx,8), %rsi     # right state

    # Check tiny: min(rhoL,rhoR,pL,pR) < tiny ?
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    movsd 32(%rdi), %xmm2
    movsd 32(%rsi), %xmm3
    movapd %xmm0, %xmm4
    minsd  %xmm1, %xmm4
    minsd  %xmm2, %xmm4
    minsd  %xmm3, %xmm4
    ucomisd %xmm8, %xmm4
    jae   .Lcompute_flux

    # zero flux
    movq  %rax, %rcx
    imulq $5, %rcx
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    movsd %xmm0, 8(%r12,%rcx,8)
    movsd %xmm0, 16(%r12,%rcx,8)
    movsd %xmm0, 24(%r12,%rcx,8)
    movsd %xmm0, 32(%r12,%rcx,8)
    jmp .Lnext_face

.Lcompute_flux:
    # cL = sqrt(gammaL*pL/rhoL)
    movsd 40(%rdi), %xmm0
    mulsd  %xmm2, %xmm0
    divsd  %xmm1, %xmm0
    sqrtsd %xmm0, %xmm4          # cL
    # cR = sqrt(gammaR*pR/rhoR)
    movsd 40(%rsi), %xmm0
    mulsd  %xmm3, %xmm0
    divsd  %xmm1, %xmm0
    sqrtsd %xmm0, %xmm5          # cR

    movsd 8(%rdi), %xmm0         # uL
    movsd 8(%rsi), %xmm1         # uR
    movsd 16(%rdi), %xmm2        # vL
    movsd 24(%rdi), %xmm3        # wL
    movsd 16(%rsi), %xmm13       # vR
    movsd 24(%rsi), %xmm14       # wR

    # SL = min(uL-cL, uR-cR)
    movapd %xmm0, %xmm6
    subsd  %xmm4, %xmm6
    movapd %xmm1, %xmm7
    subsd  %xmm5, %xmm7
    minsd  %xmm6, %xmm7
    movsd  %xmm7, %xmm15         # SL

    # SR = max(uL+cL, uR+cR)
    movapd %xmm0, %xmm6
    addsd  %xmm4, %xmm6
    movapd %xmm1, %xmm7
    addsd  %xmm5, %xmm7
    maxsd  %xmm6, %xmm7
    movsd  %xmm7, %xmm12         # SR

    # Load conserved vectors
    movsd (%rdi), %xmm0          # rhoL
    movsd 8(%rdi), %xmm1         # uL
    movsd 16(%rdi), %xmm2        # vL
    movsd 24(%rdi), %xmm3        # wL
    movsd 48(%rdi), %xmm4        # eL

    # Left conserved [5 doubles]
    movsd %xmm0, -40(%rsp)        # rhoL
    movapd %xmm0, %xmm5
    mulsd  %xmm1, %xmm5
    movsd %xmm5, -32(%rsp)        # rhoL*uL
    movapd %xmm0, %xmm5
    mulsd  %xmm2, %xmm5
    movsd %xmm5, -24(%rsp)        # rhoL*vL
    movapd %xmm0, %xmm5
    mulsd  %xmm3, %xmm5
    movsd %xmm5, -16(%rsp)        # rhoL*wL
    # energyL
    movapd %xmm1, %xmm5
    mulsd  %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd  %xmm2, %xmm6
    addsd  %xmm5, %xmm6
    movapd %xmm3, %xmm5
    mulsd  %xmm3, %xmm5
    addsd  %xmm6, %xmm5
    mulsd  %xmm0, %xmm5
    mulsd  .Lhalf(%rip), %xmm5
    addsd  %xmm4, %xmm5
    movsd %xmm5, -8(%rsp)         # energyL

    # Right conserved
    movsd (%rsi), %xmm0          # rhoR
    movsd 8(%rsi), %xmm1         # uR
    movsd 16(%rsi), %xmm2        # vR
    movsd 24(%rsi), %xmm3        # wR
    movsd 48(%rsi), %xmm4        # eR

    movsd %xmm0, -80(%rsp)        # rhoR
    movapd %xmm0, %xmm5
    mulsd  %xmm1, %xmm5
    movsd %xmm5, -72(%rsp)        # rhoR*uR
    movapd %xmm0, %xmm5
    mulsd  %xmm2, %xmm5
    movsd %xmm5, -64(%rsp)        # rhoR*vR
    movapd %xmm0, %xmm5
    mulsd  %xmm3, %xmm5
    movsd %xmm5, -56(%rsp)        # rhoR*wR
    movapd %xmm1, %xmm5
    mulsd  %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd  %xmm2, %xmm6
    addsd  %xmm5, %xmm6
    movapd %xmm3, %xmm5
    mulsd  %xmm3, %xmm5
    addsd  %xmm6, %xmm5
    mulsd  %xmm0, %xmm5
    mulsd  .Lhalf(%rip), %xmm5
    addsd  %xmm4, %xmm5
    movsd %xmm5, -48(%rsp)        # energyR

    # Physical flux left: [rhoL*uL, rhoL*uL^2+pL, rhoL*vL*uL, rhoL*wL*uL, (energyL+pL)*uL]
    movsd (%rdi), %xmm0          # rhoL
    movsd 8(%rdi), %xmm1         # uL
    movsd 16(%rdi), %xmm2        # vL
    movsd 24(%rdi), %xmm3        # wL
    movsd 48(%rdi), %xmm4        # eL
    movsd 32(%rdi), %xmm5        # pL

    movapd %xmm0, %xmm6
    mulsd  %xmm1, %xmm6          # rhoL*uL
    movsd %xmm6, -120(%rsp)      # fL0
    movapd %xmm6, %xmm7
    mulsd  %xmm1, %xmm7
    addsd  %xmm5, %xmm7          # rhoL*uL^2+pL
    movsd %xmm7, -112(%rsp)      # fL1
    movapd %xmm0, %xmm7
    mulsd  %xmm2, %xmm7
    mulsd  %xmm1, %xmm7
    movsd %xmm7, -104(%rsp)      # fL2
    movapd %xmm0, %xmm7
    mulsd  %xmm3, %xmm7
    mulsd  %xmm1, %xmm7
    movsd %xmm7, -96(%rsp)       # fL3
    movapd %xmm4, %xmm7
    addsd  %xmm5, %xmm7
    mulsd  %xmm1, %xmm7
    movsd %xmm7, -88(%rsp)       # fL4

    # Physical flux right
    movsd (%rsi), %xmm0          # rhoR
    movsd 8(%rsi), %xmm1         # uR
    movsd 16(%rsi), %xmm2        # vR
    movsd 24(%rsi), %xmm3        # wR
    movsd 48(%rsi), %xmm4        # eR
    movsd 32(%rsi), %xmm5        # pR

    movapd %xmm0, %xmm6
    mulsd  %xmm1, %xmm6          # rhoR*uR
    movsd %xmm6, -160(%rsp)      # fR0
    movapd %xmm6, %xmm7
    mulsd  %xmm1, %xmm7
    addsd  %xmm5, %xmm7
    movsd %xmm7, -152(%rsp)      # fR1
    movapd %xmm0, %xmm7
    mulsd  %xmm2, %xmm7
    mulsd  %xmm1, %xmm7
    movsd %xmm7, -144(%rsp)      # fR2
    movapd %xmm0, %xmm7
    mulsd  %xmm3, %xmm7
    mulsd  %xmm1, %xmm7
    movsd %xmm7, -136(%rsp)      # fR3
    movapd %xmm4, %xmm7
    addsd  %xmm5, %xmm7
    mulsd  %xmm1, %xmm7
    movsd %xmm7, -128(%rsp)      # fR4

    # Check hybrid & shock
    testl %r13d, %r13d
    je    .Lnon_hybrid

    # check shock flags
    movq  %rax, %rcx
    movq  (%rbx,%rcx,8), %rdx      # shock[f]   cell f-1 index f
    testq %rdx, %rdx
    jne   .Luse_hll
    leaq  1(%rax), %rcx
    movq  (%rbx,%rcx,8), %rdx      # shock[f+1] cell f
    testq %rdx, %rdx
    jne   .Luse_hll
    jmp   .Lnon_hybrid

.Luse_hll:
    # HLL flux
    movsd %xmm15, %xmm0           # SL
    movsd %xmm12, %xmm1           # SR
    movsd %xmm0, %xmm2
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja   .Luse_left_flux
    movsd %xmm2, %xmm2
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jb   .Luse_right_flux
    jmp .Lhll_formula

.Luse_left_flux:
    movq  %rax, %rcx
    imulq $5, %rcx
    movsd -120(%rsp), %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    movsd -112(%rsp), %xmm0
    movsd %xmm0, 8(%r12,%rcx,8)
    movsd -104(%rsp), %xmm0
    movsd %xmm0, 16(%r12,%rcx,8)
    movsd -96(%rsp), %xmm0
    movsd %xmm0, 24(%r12,%rcx,8)
    movsd -88(%rsp), %xmm0
    movsd %xmm0, 32(%r12,%rcx,8)
    jmp .Lnext_face

.Luse_right_flux:
    movq  %rax, %rcx
    imulq $5, %rcx
    movsd -160(%rsp), %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    movsd -152(%rsp), %xmm0
    movsd %xmm0, 8(%r12,%rcx,8)
    movsd -144(%rsp), %xmm0
    movsd %xmm0, 16(%r12,%rcx,8)
    movsd -136(%rsp), %xmm0
    movsd %xmm0, 24(%r12,%rcx,8)
    movsd -128(%rsp), %xmm0
    movsd %xmm0, 32(%r12,%rcx,8)
    jmp .Lnext_face

.Lhll_formula:
    # F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    movsd -120(%rsp), %xmm0       # FL0
    mulsd %xmm1, %xmm0            # SR*FL0
    movsd -160(%rsp), %xmm2       # FR0
    mulsd %xmm15, %xmm2           # SL*FR0
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm3
    movsd %xmm12, %xmm0           # SL (actually use SL for SR*SL)
    movsd %xmm12, %xmm4
    movsd %xmm15, %xmm5
    mulsd %xmm5, %xmm4            # SL*SR
    movsd -80(%rsp), %xmm5        # UR0
    movsd -40(%rsp), %xmm6        # UL0
    subsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm12, %xmm0
    subsd %xmm15, %xmm0           # SR-SL
    divsd %xmm0, %xmm3
    movq  %rax, %rcx
    imulq $5, %rcx
    movsd %xmm3, (%r12,%rcx,8)

    # component 1
    movsd -112(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    movsd -152(%rsp), %xmm2
    mulsd %xmm15, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm3
    movsd %xmm12, %xmm4
    mulsd %xmm15, %xmm4
    movsd -72(%rsp), %xmm5
    movsd -32(%rsp), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm12, %xmm0
    subsd %xmm15, %xmm0
    divsd %xmm0, %xmm3
    movsd %xmm3, 8(%r12,%rcx,8)

    # component 2
    movsd -104(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    movsd -144(%rsp), %xmm2
    mulsd %xmm15, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm3
    movsd %xmm12, %xmm4
    mulsd %xmm15, %xmm4
    movsd -64(%rsp), %xmm5
    movsd -24(%rsp), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm12, %xmm0
    subsd %xmm15, %xmm0
    divsd %xmm0, %xmm3
    movsd %xmm3, 16(%r12,%rcx,8)

    # component 3
    movsd -96(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    movsd -136(%rsp), %xmm2
    mulsd %xmm15, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm3
    movsd %xmm12, %xmm4
    mulsd %xmm15, %xmm4
    movsd -56(%rsp), %xmm5
    movsd -16(%rsp), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm12, %xmm0
    subsd %xmm15, %xmm0
    divsd %xmm0, %xmm3
    movsd %xmm3, 24(%r12,%rcx,8)

    # component 4
    movsd -88(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    movsd -128(%rsp), %xmm2
    mulsd %xmm15, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, %xmm3
    movsd %xmm12, %xmm4
    mulsd %xmm15, %xmm4
    movsd -48(%rsp), %xmm5
    movsd -8(%rsp), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm12, %xmm0
    subsd %xmm15, %xmm0
    divsd %xmm0, %xmm3
    movsd %xmm3, 32(%r12,%rcx,8)
    jmp .Lnext_face

.Lnon_hybrid:
    # non-hybrid
    # SL >= 0
    xorps %xmm2, %xmm2
    ucomisd %xmm2, %xmm15
    jae  .Luse_left_flux2
    # SR < 0
    ucomisd %xmm2, %xmm12
    jb   .Luse_right_flux2
    jmp .Lhll_nonhybrid

.Luse_left_flux2:
    movq  %rax, %rcx
    imulq $5, %rcx
    movsd -120(%rsp), %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    movsd -112(%rsp), %xmm0
    movsd %xmm0, 8(%r12,%rcx,8)
    movsd -104(%rsp), %xmm0
    movsd %xmm0, 16(%r12,%rcx,8)
    movsd -96(%rsp), %xmm0
    movsd %xmm0, 24(%r12,%rcx,8)
    movsd -88(%rsp), %xmm0
    movsd %xmm0, 32(%r12,%rcx,8)
    jmp .Lnext_face

.Luse_right_flux2:
    movq  %rax, %rcx
    imulq $5, %rcx
    movsd -160(%rsp), %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    movsd -152(%rsp), %xmm0
    movsd %xmm0, 8(%r12,%rcx,8)
    movsd -144(%rsp), %xmm0
    movsd %xmm0, 16(%r12,%rcx,8)
    movsd -136(%rsp), %xmm0
    movsd %xmm0, 24(%r12,%rcx,8)
    movsd -128(%rsp), %xmm0
    movsd %xmm0, 32(%r12,%rcx,8)
    jmp .Lnext_face

.Lhll_nonhybrid:
    # Compute mR, mL, qs, ps
    movsd (%rdi), %xmm0           # rhoL
    movsd 8(%rdi), %xmm1          # uL
    movsd %xmm15, %xmm2           # SL
    movapd %xmm2, %xmm3
    subsd  %xmm1, %xmm3           # SL-uL
    mulsd  %xmm0, %xmm3           # mL = rhoL*(SL-uL)

    movsd (%rsi), %xmm4           # rhoR
    movsd 8(%rsi), %xmm5          # uR
    movsd %xmm12, %xmm6           # SR
    movapd %xmm6, %xmm7
    subsd  %xmm5, %xmm7           # SR-uR
    mulsd  %xmm4, %xmm7           # mR = rhoR*(SR-uR)

    # qs = (mR*uR - mL*uL + pL - pR) / (mR - mL)
    movapd %xmm7, %xmm0
    mulsd  %xmm5, %xmm0           # mR*uR
    movapd %xmm3, %xmm1
    mulsd  %xmm1, %xmm0           # - mL*uL
    subsd  %xmm0, %xmm0
    # redo
    movapd %xmm7, %xmm0
    mulsd  %xmm5, %xmm0
    movapd %xmm3, %xmm1
    mulsd  %xmm1, %xmm1           # mL*uL
    subsd  %xmm1, %xmm0
    movsd  32(%rdi), %xmm1        # pL
    addsd  %xmm1, %xmm0
    movsd  32(%rsi), %xmm1        # pR
    subsd  %xmm1, %xmm0
    movapd %xmm7, %xmm1
    subsd  %xmm3, %xmm1           # mR-mL
    divsd  %xmm1, %xmm0           # qs

    movsd  %xmm0, -200(%rsp)      # save qs

    # ps = mL*(qs-uL) + pL
    movapd %xmm0, %xmm1
    subsd  %xmm5, %xmm1           # qs-uR? Actually need qs-uL
    # use uL from xmm? save uL
    movsd  8(%rdi), %xmm2
    movapd %xmm0, %xmm1
    subsd  %xmm2, %xmm1           # qs-uL
    mulsd  %xmm3, %xmm1           # mL*(qs-uL)
    movsd  32(%rdi), %xmm2
    addsd  %xmm2, %xmm1           # +pL
    movsd  %xmm1, -192(%rsp)      # save ps

    # choose side: if qs >= 0 use left with S=SL else right with S=SR
    xorps  %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jae   .Luse_left_star
    jmp   .Luse_right_star

.Luse_left_star:
    # S=SL, u=uL, rho=rhoL, etc
    movsd %xmm15, %xmm0           # S
    movsd 8(%rdi), %xmm1          # uL
    movsd (%rdi), %xmm2           # rhoL
    movsd 16(%rdi), %xmm3         # vL
    movsd 24(%rdi), %xmm4         # wL
    movsd 48(%rdi), %xmm5         # eL
    movsd 32(%rdi), %xmm6         # pL
    jmp .Lcompute_star

.Luse_right_star:
    movsd %xmm12, %xmm0           # S
    movsd 8(%rsi), %xmm1          # uR
    movsd (%rsi), %xmm2           # rhoR
    movsd 16(%rsi), %xmm3         # vR
    movsd 24(%rsi), %xmm4         # wR
    movsd 48(%rsi), %xmm5         # eR
    movsd 32(%rsi), %xmm6         # pR
    jmp .Lcompute_star

.Lcompute_star:
    # k = S-u, d = S-qs
    movapd %xmm0, %xmm7
    subsd  %xmm1, %xmm7           # k
    movsd  -200(%rsp), %xmm8      # qs
    movapd %xmm0, %xmm9
    subsd  %xmm8, %xmm9           # d

    # star state = [rho*k/d, rho*k/d*qs, rho*v*k/d, rho*w*k/d, (e*k+ps*qs-p*u)/d]
    movapd %xmm2, %xmm10
    mulsd  %xmm7, %xmm10
    divsd  %xmm9, %xmm10          # rho*k/d
    movapd %xmm10, %xmm11
    mulsd  %xmm8, %xmm11          # rho*k/d*qs
    movapd %xmm2, %xmm12
    mulsd  %xmm3, %xmm12
    mulsd  %xmm7, %xmm12
    divsd  %xmm9, %xmm12          # rho*v*k/d
    movapd %xmm2, %xmm13
    mulsd  %xmm4, %xmm13
    mulsd  %xmm7, %xmm13
    divsd  %xmm9, %xmm13          # rho*w*k/d
    movapd %xmm5, %xmm14
    mulsd  %xmm7, %xmm14          # e*k
    movsd  -192(%rsp), %xmm15     # ps
    movapd %xmm15, %xmm15
    mulsd  %xmm8, %xmm15          # ps*qs
    addsd  %xmm15, %xmm14
    movapd %xmm6, %xmm15
    mulsd  %xmm1, %xmm15          # p*u
    subsd  %xmm15, %xmm14
    divsd  %xmm9, %xmm14          # (e*k+ps*qs-p*u)/d

    # Choose flux side: left or right based on qs >= 0
    movsd  -200(%rsp), %xmm1
    xorps  %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jae   .Lflux_left_side
    # right side flux
    movsd -160(%rsp), %xmm0
    mulsd  %xmm12, %xmm0          # SR*star0
    movsd  -80(%rsp), %xmm1
    subsd  %xmm1, %xmm0           # SR*(star0 - U0)
    add  $-120, %rsp
    movsd -120(%rsp), %xmm1
    # no, this is getting messy

    # Let's just directly compute using saved values
    # left side used: fluxL + S*(star - UL)
    # use left flux stored at -120..-88 and UL at -40..-8
    movsd %xmm10, %xmm0           # star0
    movsd -40(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0           # SL * (star0-UL0)
    movsd -120(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movq  %rax, %rcx
    imulq $5, %rcx
    movsd %xmm0, (%r12,%rcx,8)

    # star1
    movapd %xmm11, %xmm0
    movsd -32(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0           # SL*(star1-UL1)
    movsd -112(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r12,%rcx,8)

    # star2
    movapd %xmm12, %xmm0
    movsd -24(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -104(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r12,%rcx,8)

    # star3
    movapd %xmm13, %xmm0
    movsd -16(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -96(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r12,%rcx,8)

    # star4
    movapd %xmm14, %xmm0
    movsd -8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -88(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r12,%rcx,8)

    jmp .Lviscosity

.Lflux_left_side:
    # left side: fluxL + SL*(star-UL)
    movapd %xmm10, %xmm0
    movsd -40(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -120(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movq  %rax, %rcx
    imulq $5, %rcx
    movsd %xmm0, (%r12,%rcx,8)

    movapd %xmm11, %xmm0
    movsd -32(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -112(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r12,%rcx,8)

    movapd %xmm12, %xmm0
    movsd -24(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -104(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r12,%rcx,8)

    movapd %xmm13, %xmm0
    movsd -16(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -96(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r12,%rcx,8)

    movapd %xmm14, %xmm0
    movsd -8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd -88(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r12,%rcx,8)

    jmp .Lviscosity

.Lviscosity:
    # cvisc != 0
    movsd .Lzero(%rip), %xmm0
    ucomisd %xmm0, %xmm11
    je   .Lnext_face

    # nu = cvisc * max(u_A - u_B, 0)
    movsd 8(%rdi), %xmm0          # uA
    movsd 8(%rsi), %xmm1          # uB
    subsd %xmm1, %xmm0
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd %xmm11, %xmm0           # nu

    # add nu*(U_A - U_B) to each component
    movq  %rax, %rcx
    imulq $5, %rcx

    # comp0
    movsd -40(%rsp), %xmm1
    movsd -80(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r12,%rcx,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%rcx,8)

    # comp1
    movsd -32(%rsp), %xmm1
    movsd -72(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 8(%r12,%rcx,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r12,%rcx,8)

    # comp2
    movsd -24(%rsp), %xmm1
    movsd -64(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 16(%r12,%rcx,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%r12,%rcx,8)

    # comp3
    movsd -16(%rsp), %xmm1
    movsd -56(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 24(%r12,%rcx,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%r12,%rcx,8)

    # comp4
    movsd -8(%rsp), %xmm1
    movsd -48(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%r12,%rcx,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%r12,%rcx,8)

    jmp .Lnext_face

.Lnext_face:
    incq  %rax
    jmp .Lriemann
.Lriemann_done:

    # restore stack
    movq  %rbp, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.section .rodata
.Labs_mask:  .quad 0x7fffffffffffffff
.L1e99:      .double 1e-99
.L1e36:      .double 1e-36
.Lp85:       .double 0.85
.Lp75:       .double 0.75
.Lp50:       .double 0.50
.Lp10:       .double 0.10
.Lzero:      .double 0.0
.Lone:       .double 1.0
.Lhalf:      .double 0.5
.L13_12:     .double 1.0833333333333333
.L1_4:       .double 0.25
.L1_6:       .double 0.16666666666666666
.L3_10:      .double 0.3
.L6_10:      .double 0.6
.L1_10:      .double 0.1
