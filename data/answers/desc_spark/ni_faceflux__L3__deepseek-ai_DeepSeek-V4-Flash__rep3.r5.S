.text
.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $512, %rsp

    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    movq 16(%rbp), %r15        # flux
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movq %rcx, %r11            # hybrid

    # save the scalar args on stack
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)

    # allocate arrays: coeff (n+2)*8, right and left (n+2)*56 each
    leaq 2(%r12), %rax         # n+2
    imulq $8, %rax, %rbx       # coeff size
    subq %rbx, %rsp
    movq %rsp, %rsi            # coeff base
    imulq $56, %rax, %rax      # (n+2)*56
    subq %rax, %rsp
    movq %rsp, %r8             # right base
    subq %rax, %rsp
    movq %rsp, %r9             # left base

    # ------------------------------------------------------------------
    # constants
    # .LC0=1.0, .LC1=0.85, .LC2=0.10, .LC3=0.75, .LC4=0.50,
    # .LC5=13/12, .LC6=1e-36, .LC7=0.1, .LC8=0.6, .LC9=0.3,
    # .LC10=1e-99, .LC11=0.0, .LC12=0.5
    # ------------------------------------------------------------------
    movq $0x3ff0000000000000, %rax   # 1.0
    movq %rax, -40(%rbp)
    movq $0x3feccccccccccccd, %rax   # 0.85
    movq %rax, -48(%rbp)
    movq $0x3fb999999999999a, %rax   # 0.10
    movq %rax, -56(%rbp)
    movq $0x3fe8000000000000, %rax   # 0.75
    movq %rax, -64(%rbp)
    movq $0x3fe0000000000000, %rax   # 0.50
    movq %rax, -72(%rbp)
    movq $0x3ff1555555555555, %rax   # 13/12 = 1.0833333333333333
    movq %rax, -80(%rbp)
    movq $0x3b4b8f4f4f4f4f4f, %rax   # 1e-36 (approx)
    movq %rax, -88(%rbp)
    movq $0x3fb999999999999a, %rax   # 0.1
    movq %rax, -96(%rbp)
    movq $0x3fe3333333333333, %rax   # 0.6
    movq %rax, -104(%rbp)
    movq $0x3fd3333333333333, %rax   # 0.3
    movq %rax, -112(%rbp)
    movq $0x3b0a5b5f5b5d7b1a, %rax   # 1e-99 (approx)
    movq %rax, -120(%rbp)
    movq $0x0000000000000000, %rax   # 0.0
    movq %rax, -128(%rbp)
    movq $0x3fe0000000000000, %rax   # 0.5
    movq %rax, -136(%rbp)

    # ------------------------------------------------------------------
    # Step 1: Flattening
    # ------------------------------------------------------------------
    movq $-1, %r10
.flatten_loop:
    cmpq %r12, %r10
    jg .flatten_done

    leaq 3(%r10), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax            # cell c base

    # d = |p(c-1)-p(c+1)|
    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm1
    subsd %xmm1, %xmm0
    movq %xmm0, %rdx
    andq $0x7fffffffffffffff, %rdx
    movq %rdx, %xmm0           # d_abs

    # den = max(|p(c-2)-p(c+2)|, 1e-99)
    movsd -112(%rax), %xmm1
    movsd 112(%rax), %xmm2
    subsd %xmm2, %xmm1
    movq %xmm1, %rdx
    andq $0x7fffffffffffffff, %rdx
    movq %rdx, %xmm1
    movsd -120(%rbp), %xmm2    # 1e-99
    maxsd %xmm2, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2         # b

    # z = d / (gamma * p(c))
    movsd 40(%rax), %xmm3      # gamma
    mulsd 32(%rax), %xmm3      # gamma*p
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4         # z

    # compare u_c and u_c+1
    movsd 8(%rax), %xmm5       # u(c)
    movsd 64(%rax), %xmm6      # u(c+1)
    comisd %xmm5, %xmm6
    jae .flatten_one

    # both parts
    movsd -48(%rbp), %xmm0     # 0.85
    subsd %xmm2, %xmm0
    movsd -56(%rbp), %xmm1     # 0.10
    divsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1    # 0.0
    maxsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1     # 1.0
    minsd %xmm1, %xmm0

    movsd -64(%rbp), %xmm2     # 0.75
    subsd %xmm4, %xmm2
    movsd -72(%rbp), %xmm3     # 0.50
    divsd %xmm3, %xmm2
    movsd -128(%rbp), %xmm3    # 0.0
    maxsd %xmm3, %xmm2
    movsd -40(%rbp), %xmm3     # 1.0
    minsd %xmm3, %xmm2

    maxsd %xmm2, %xmm0
    movsd -40(%rbp), %xmm1     # 1.0
    minsd %xmm1, %xmm0
    jmp .flatten_store

.flatten_one:
    movsd -40(%rbp), %xmm0     # 1.0

.flatten_store:
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    addq %rsi, %rax
    movsd %xmm0, (%rax)

    incq %r10
    jmp .flatten_loop
.flatten_done:

    # ------------------------------------------------------------------
    # Step 2: Reconstruction
    # ------------------------------------------------------------------
    movq $-1, %r10
.recon_loop_c:
    cmpq %r12, %r10
    jg .recon_done

    xorq %r11, %r11
.recon_loop_v:
    cmpq $7, %r11
    jge .recon_next_c

    leaq 3(%r10), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    leaq (%rax,%r11,8), %rax   # variable v pointer

    # s0..s4
    movsd -112(%rax), %xmm0    # s0
    movsd -56(%rax), %xmm1     # s1
    movsd (%rax), %xmm2        # s2
    movsd 56(%rax), %xmm3      # s3
    movsd 112(%rax), %xmm4     # s4

    # b1
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5         # s0-2s1+s2
    mulsd %xmm5, %xmm5
    movsd -80(%rbp), %xmm6     # 13/12
    mulsd %xmm6, %xmm5
    movsd %xmm0, %xmm6
    addpd %xmm6, %xmm6         # 2*s0
    movsd %xmm1, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm7, %xmm7         # 4*s1
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8         # 2s0-4s1
    movsd %xmm2, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm7, %xmm7
    addpd %xmm7, %xmm7         # 6*s2
    # actually use scalar: 3*s2
    movsd %xmm2, %xmm7
    mulsd $3.0, %xmm7
    addsd %xmm7, %xmm8         # 2s0-4s1+3s2
    mulsd %xmm8, %xmm8
    mulsd -136(%rbp), %xmm8    # 0.5*...  wait we need 0.25
    # 0.25 = 0.5*0.5
    movsd -136(%rbp), %xmm9
    mulsd %xmm9, %xmm8         # 0.25*(...)^2
    addsd %xmm5, %xmm8
    movsd %xmm8, -144(%rbp)    # b1

    # b2
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5         # s1-2s2+s3
    mulsd %xmm5, %xmm5
    movsd -80(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6         # s1-s3
    mulsd %xmm6, %xmm6
    mulsd -136(%rbp), %xmm6
    mulsd -136(%rbp), %xmm6    # 0.25
    addsd %xmm5, %xmm6
    movsd %xmm6, -152(%rbp)    # b2

    # b3
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5         # s2-2s3+s4
    mulsd %xmm5, %xmm5
    movsd -80(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd $3.0, %xmm6
    movsd %xmm3, %xmm7
    mulsd $4.0, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6         # 3s2-4s3+s4
    mulsd %xmm6, %xmm6
    mulsd -136(%rbp), %xmm6
    mulsd -136(%rbp), %xmm6    # 0.25
    addsd %xmm5, %xmm6
    movsd %xmm6, -160(%rbp)    # b3

    # tau = |b1-b3|
    movsd -144(%rbp), %xmm5
    subsd -160(%rbp), %xmm5
    movq %xmm5, %rdx
    andq $0x7fffffffffffffff, %rdx
    movq %rdx, %xmm5

    # c1,c2,c3
    movsd -144(%rbp), %xmm6
    movsd -88(%rbp), %xmm7     # 1e-36
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd -40(%rbp), %xmm6     # 1.0
    addsd %xmm6, %xmm7
    movsd %xmm7, -168(%rbp)    # c1

    movsd -152(%rbp), %xmm6
    movsd -88(%rbp), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd -40(%rbp), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -176(%rbp)    # c2

    movsd -160(%rbp), %xmm6
    movsd -88(%rbp), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd -40(%rbp), %xmm6
    addsd %xmm6, %xmm7
    movsd %xmm7, -184(%rbp)    # c3

    # right weights: 0.1*c1, 0.6*c2, 0.3*c3
    movsd -168(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd -104(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    mulsd -112(%rbp), %xmm2
    # sum
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2

    # right value
    movsd %xmm0, %xmm5
    # part1
    movsd %xmm0, %xmm6
    addsd %xmm6, %xmm6         # 2*s0
    movsd %xmm1, %xmm7
    mulsd $-7.0, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd $11.0, %xmm7
    addsd %xmm7, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    # part2
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd $5.0, %xmm7
    subsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    mulsd $2.0, %xmm6
    addsd %xmm6, %xmm7
    divsd $6.0, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm5
    # part3
    movsd %xmm2, %xmm6
    mulsd $2.0, %xmm6
    movsd %xmm3, %xmm7
    mulsd $5.0, %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm4, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5

    # mix with cell value
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    addq %rsi, %rax
    movsd (%rax), %xmm6        # coeff
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    movsd -40(%rbp), %xmm8     # 1.0
    subsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm7, %xmm9

    # store right
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r8, %rax
    leaq (%rax,%r11,8), %rax
    movsd %xmm9, (%rax)

    # left weights: 0.3*c1, 0.6*c2, 0.1*c3
    movsd -168(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    mulsd -104(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    mulsd -96(%rbp), %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2

    # left value
    movsd %xmm0, %xmm5
    # part1
    movsd %xmm1, %xmm6
    mulsd $5.0, %xmm6
    subsd %xmm0, %xmm6
    movsd %xmm2, %xmm7
    mulsd $2.0, %xmm7
    addsd %xmm7, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5
    # part2
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    movsd %xmm2, %xmm7
    mulsd $5.0, %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm3, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    # part3
    movsd %xmm2, %xmm6
    mulsd $11.0, %xmm6
    movsd %xmm3, %xmm7
    mulsd $-7.0, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5

    # mix
    movsd %xmm6, %xmm7
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm7, %xmm9

    # store left
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r9, %rax
    leaq (%rax,%r11,8), %rax
    movsd %xmm9, (%rax)

    # check (right-s2)*(s2-left) <= 0
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r8, %rax
    movsd (%rax), %xmm0        # right
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3         # right-s2
    movsd %xmm2, %xmm4
    subsd %xmm9, %xmm4         # s2-left
    mulsd %xmm4, %xmm3
    movsd -128(%rbp), %xmm4    # 0.0
    comisd %xmm4, %xmm3
    ja .skip_clamp

    movsd %xmm2, (%rax)
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r9, %rax
    leaq (%rax,%r11,8), %rax
    movsd %xmm2, (%rax)
    jmp .after_clamp

.skip_clamp:
    cmpq $0, %r11
    jne .check_pressure
    movsd -16(%rbp), %xmm4     # smalldens
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r8, %rax
    leaq (%rax,%r11,8), %rax
    movsd (%rax), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rax)
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r9, %rax
    leaq (%rax,%r11,8), %rax
    movsd (%rax), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rax)
    jmp .after_clamp

.check_pressure:
    cmpq $4, %r11
    jne .after_clamp
    movsd -24(%rbp), %xmm4     # smallpres
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r8, %rax
    leaq (%rax,%r11,8), %rax
    movsd (%rax), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rax)
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r9, %rax
    leaq (%rax,%r11,8), %rax
    movsd (%rax), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rax)

.after_clamp:
    incq %r11
    jmp .recon_loop_v

.recon_next_c:
    incq %r10
    jmp .recon_loop_c
.recon_done:

    # ------------------------------------------------------------------
    # Step 3: Riemann solver
    # ------------------------------------------------------------------
    movq $0, %r10
.flux_loop:
    cmpq %r12, %r10
    jg .flux_done

    # left state = right[(f)*7 + ..]
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoL
    movsd 8(%rax), %xmm1       # uL
    movsd 16(%rax), %xmm2      # vL
    movsd 24(%rax), %xmm3      # wL
    movsd 32(%rax), %xmm4      # pL
    movsd 40(%rax), %xmm5      # gammaL
    movsd 48(%rax), %xmm6      # eL

    # right state = left[(f+1)*7 + ..]
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm7        # rhoR
    movsd 8(%rax), %xmm8       # uR
    movsd 16(%rax), %xmm9      # vR
    movsd 24(%rax), %xmm10     # wR
    movsd 32(%rax), %xmm11     # pR
    movsd 40(%rax), %xmm12     # gammaR
    movsd 48(%rax), %xmm13     # eR

    # tiny check
    movsd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    movsd -8(%rbp), %xmm15     # tiny
    comisd %xmm15, %xmm14
    jae .not_tiny

    # zero flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -128(%rbp), %xmm0    # 0.0
    movsd %xmm0, (%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.not_tiny:
    # sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14      # cL
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15      # cR

    # SL = min(uL-cL, uR-cR)
    movsd %xmm1, %xmm2
    subsd %xmm14, %xmm2        # uL-cL
    movsd %xmm8, %xmm3
    subsd %xmm15, %xmm3        # uR-cR
    minsd %xmm3, %xmm2
    movsd %xmm2, -192(%rbp)    # SL

    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm3
    addsd %xmm14, %xmm3        # uL+cL
    movsd %xmm8, %xmm4
    addsd %xmm15, %xmm4        # uR+cR
    maxsd %xmm4, %xmm3
    movsd %xmm3, -200(%rbp)    # SR

    # conserved vectors
    # left conserved:
    movsd %xmm0, -208(%rbp)    # rhoL
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -216(%rbp)   # rhoL uL
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14        # but xmm2 currently = SL, reload vL
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 16(%rax), %xmm2      # vL
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -224(%rbp)   # rhoL vL
    movsd 24(%rax), %xmm3      # wL
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -232(%rbp)   # rhoL wL
    movsd 8(%rax), %xmm1       # uL
    movsd 48(%rax), %xmm6      # eL
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14        # uL^2
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15        # vL^2
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15        # wL^2
    addsd %xmm14, %xmm15
    mulsd %xmm0, %xmm15        # rhoL*sum
    mulsd -136(%rbp), %xmm15   # 0.5
    addsd %xmm6, %xmm15        # +eL
    movsd %xmm15, -240(%rbp)   # E_L

    # right conserved
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm7        # rhoR
    movsd 8(%rax), %xmm8       # uR
    movsd 16(%rax), %xmm9      # vR
    movsd 24(%rax), %xmm10     # wR
    movsd 48(%rax), %xmm13     # eR

    movsd %xmm7, -248(%rbp)    # rhoR
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -256(%rbp)   # rhoR uR
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -264(%rbp)   # rhoR vR
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -272(%rbp)   # rhoR wR

    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm14, %xmm15
    mulsd %xmm7, %xmm15
    mulsd -136(%rbp), %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -280(%rbp)   # E_R

    # physical fluxes
    # left flux
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoL
    movsd 8(%rax), %xmm1       # uL
    movsd 16(%rax), %xmm2      # vL
    movsd 24(%rax), %xmm3      # wL
    movsd 32(%rax), %xmm4      # pL
    movsd -240(%rbp), %xmm6    # E_L

    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -288(%rbp)   # F_L0
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, -296(%rbp)   # F_L1
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -304(%rbp)   # F_L2
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -312(%rbp)   # F_L3
    movsd %xmm6, %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -320(%rbp)   # F_L4

    # right flux
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm7
    movsd 8(%rax), %xmm8
    movsd 16(%rax), %xmm9
    movsd 24(%rax), %xmm10
    movsd 32(%rax), %xmm11
    movsd -280(%rbp), %xmm13   # E_R

    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -328(%rbp)   # F_R0
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, -336(%rbp)   # F_R1
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -344(%rbp)   # F_R2
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -352(%rbp)   # F_R3
    movsd %xmm13, %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -360(%rbp)   # F_R4

    # hybrid path check
    cmpq $0, %r11
    je .hllc_path

    movq %r14, %rax
    movq %r10, %rdx
    movq (%rax,%rdx,8), %rbx   # shock[f]
    testq %rbx, %rbx
    jne .hll_path
    leaq 1(%r10), %rdx
    movq (%rax,%rdx,8), %rbx   # shock[f+1]
    testq %rbx, %rbx
    je .hllc_path

.hll_path:
    movsd -192(%rbp), %xmm0    # SL
    movsd -128(%rbp), %xmm1    # 0.0
    comisd %xmm1, %xmm0
    jbe .hll_sr_check
    # SL>0 -> left flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -288(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hll_sr_check:
    movsd -200(%rbp), %xmm0    # SR
    movsd -128(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .hll_formula
    # SR<0 -> right flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -328(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -352(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hll_formula:
    movsd -200(%rbp), %xmm0    # SR
    movsd -192(%rbp), %xmm1    # SL
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2         # SR-SL

    xorq %r11, %r11
.hll_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx

    leaq -288(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm3        # FL
    leaq -328(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm4        # FR
    leaq -208(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm5        # UL
    leaq -248(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm6        # UR

    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7        # SR*FL
    movsd %xmm1, %xmm8
    mulsd %xmm4, %xmm8        # SL*FR
    subsd %xmm8, %xmm7
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8        # SR*SL
    movsd %xmm6, %xmm9
    subsd %xmm5, %xmm9        # UR-UL
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    divsd %xmm2, %xmm7

    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    addq %rdx, %rax
    movsd %xmm7, (%rax)
    incq %r11
    jmp .hll_loop

.hllc_path:
    movsd -192(%rbp), %xmm0    # SL
    movsd -128(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jbe .hllc_sr_check
    # left flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -288(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hllc_sr_check:
    movsd -200(%rbp), %xmm0    # SR
    movsd -128(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_calc
    # right flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -328(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -352(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -360(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hllc_calc:
    # mL = rhoL*(SL-uL)
    movsd -208(%rbp), %xmm0    # rhoL
    movsd -216(%rbp), %xmm1    # uL
    movsd %xmm1, -368(%rbp)    # uL
    movsd -192(%rbp), %xmm2    # SL
    subsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -376(%rbp)    # mL

    # mR = rhoR*(SR-uR)
    movsd -248(%rbp), %xmm3    # rhoR
    movsd -256(%rbp), %xmm4    # uR
    movsd %xmm4, -384(%rbp)    # uR
    movsd -200(%rbp), %xmm5    # SR
    subsd %xmm4, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, -392(%rbp)    # mR

    # qs = (mR*uR - mL*uL + pL - pR)/(mR-mL)
    movsd -392(%rbp), %xmm6
    mulsd -384(%rbp), %xmm6    # mR*uR
    movsd -376(%rbp), %xmm7
    mulsd -368(%rbp), %xmm7    # mL*uL
    subsd %xmm7, %xmm6
    movsd -216(%rbp), %xmm8    # pL (actually pL is still at offset 32)
    # load pL from left state
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 32(%rax), %xmm8      # pL
    addsd %xmm8, %xmm6
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 32(%rax), %xmm9      # pR
    subsd %xmm9, %xmm6
    movsd -392(%rbp), %xmm10
    subsd -376(%rbp), %xmm10   # mR-mL
    divsd %xmm10, %xmm6
    movsd %xmm6, -400(%rbp)    # qs

    # ps = mL*(qs-uL)+pL
    movsd -376(%rbp), %xmm7
    movsd -400(%rbp), %xmm8
    subsd -368(%rbp), %xmm8    # qs-uL
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm8         # careful: need pL, use stack
    movsd -216(%rbp), %xmm9    # this is not pL; load pL again
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 32(%rax), %xmm9      # pL
    addsd %xmm9, %xmm8
    movsd %xmm8, -408(%rbp)    # ps

    # side selection
    movsd -400(%rbp), %xmm0    # qs
    movsd -128(%rbp), %xmm1    # 0.0
    comisd %xmm1, %xmm0
    jae .use_left_side

    # ---- right side ----------------
    movsd -200(%rbp), %xmm0    # S = SR
    movsd %xmm0, -416(%rbp)    # S
    movsd -248(%rbp), %xmm1    # rhoR
    movsd -384(%rbp), %xmm2    # uR
    movsd -264(%rbp), %xmm3    # vR
    movsd -272(%rbp), %xmm4    # wR
    movsd -280(%rbp), %xmm5    # ER
    movsd -408(%rbp), %xmm6    # ps
    movsd -400(%rbp), %xmm7    # qs

    movsd -416(%rbp), %xmm8    # S
    subsd %xmm2, %xmm8         # k = S-uR
    movsd %xmm8, -424(%rbp)    # k
    movsd -416(%rbp), %xmm8
    subsd %xmm7, %xmm8         # d = S-qs
    movsd %xmm8, -432(%rbp)    # d

    movsd %xmm1, %xmm8
    mulsd -424(%rbp), %xmm8
    divsd -432(%rbp), %xmm8
    movsd %xmm8, -440(%rbp)    # rho*
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm9, -448(%rbp)    # rho*qs
    movsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, -456(%rbp)    # rho*v
    movsd %xmm8, %xmm9
    mulsd %xmm4, %xmm9
    movsd %xmm9, -464(%rbp)    # rho*w
    # E* = (ER*k + ps*qs - pR*uR)/d
    movsd %xmm1, %xmm9
    mulsd %xmm2, %xmm9         # rhoR*uR
    movsd %xmm9, %xmm9
    # actually now compute energy:
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9         # uR^2
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm4, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10        # rhoR*sum
    mulsd -136(%rbp), %xmm10   # 0.5
    addsd %xmm5, %xmm10        # +ER (already total energy)
    mulsd -424(%rbp), %xmm10   # *k
    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9         # ps*qs
    addsd %xmm9, %xmm10
    # pR*uR
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 32(%rax), %xmm11     # pR
    mulsd %xmm2, %xmm11        # pR*uR
    subsd %xmm11, %xmm10
    divsd -432(%rbp), %xmm10
    movsd %xmm10, -472(%rbp)   # E*

    # flux = FR + S*(star - UR)
    movsd -416(%rbp), %xmm0    # S
    xorq %r11, %r11
.hllc_right_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    leaq -440(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm1        # star
    leaq -248(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2        # UR
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    leaq -328(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2        # FR
    addsd %xmm2, %xmm1

    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    addq %rdx, %rax
    movsd %xmm1, (%rax)
    incq %r11
    jmp .hllc_right_loop

.use_left_side:
    movsd -192(%rbp), %xmm0    # S = SL
    movsd %xmm0, -416(%rbp)
    movsd -208(%rbp), %xmm1    # rhoL
    movsd -368(%rbp), %xmm2    # uL
    movsd -224(%rbp), %xmm3    # vL
    movsd -232(%rbp), %xmm4    # wL
    movsd -240(%rbp), %xmm5    # EL
    movsd -408(%rbp), %xmm6    # ps
    movsd -400(%rbp), %xmm7    # qs

    movsd -416(%rbp), %xmm8
    subsd %xmm2, %xmm8         # k = S-uL
    movsd %xmm8, -424(%rbp)
    movsd -416(%rbp), %xmm8
    subsd %xmm7, %xmm8         # d = S-qs
    movsd %xmm8, -432(%rbp)

    movsd %xmm1, %xmm8
    mulsd -424(%rbp), %xmm8
    divsd -432(%rbp), %xmm8
    movsd %xmm8, -440(%rbp)    # rho*
    movsd %xmm8, %xmm9
    mulsd %xmm7, %xmm9
    movsd %xmm9, -448(%rbp)
    movsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, -456(%rbp)
    movsd %xmm8, %xmm9
    mulsd %xmm4, %xmm9
    movsd %xmm9, -464(%rbp)

    # E* = (EL*k + ps*qs - pL*uL)/d
    movsd %xmm2, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm4, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    mulsd -136(%rbp), %xmm10
    addsd %xmm5, %xmm10
    mulsd -424(%rbp), %xmm10
    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm10
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 32(%rax), %xmm11     # pL
    mulsd %xmm2, %xmm11        # pL*uL
    subsd %xmm11, %xmm10
    divsd -432(%rbp), %xmm10
    movsd %xmm10, -472(%rbp)

    movsd -416(%rbp), %xmm0    # S
    xorq %r11, %r11
.hllc_left_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    leaq -440(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm1
    leaq -208(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    leaq -288(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1

    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    addq %rdx, %rax
    movsd %xmm1, (%rax)
    incq %r11
    jmp .hllc_left_loop

.flux_next:
    # Step 4: viscosity
    movsd -32(%rbp), %xmm0    # cvisc
    movsd -128(%rbp), %xmm1    # 0.0
    comisd %xmm1, %xmm0
    je .visc_done

    # A = cell f-1
    movq %r13, %rax
    leaq 2(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm2        # rhoA
    movsd 8(%rax), %xmm3       # uA
    movsd 16(%rax), %xmm4      # vA
    movsd 24(%rax), %xmm5      # wA
    movsd 48(%rax), %xmm6      # eA

    # B = cell f
    addq $56, %rax
    movsd (%rax), %xmm7        # rhoB
    movsd 8(%rax), %xmm8       # uB
    movsd 16(%rax), %xmm9      # vB
    movsd 24(%rax), %xmm10     # wB
    movsd 48(%rax), %xmm11     # eB

    # nu = cvisc * max(uA-uB, 0)
    movsd %xmm3, %xmm12
    subsd %xmm8, %xmm12
    movsd -128(%rbp), %xmm13   # 0.0
    maxsd %xmm13, %xmm12
    mulsd -32(%rbp), %xmm12
    movsd %xmm12, -480(%rbp)   # nu

    # consA
    movsd %xmm2, -488(%rbp)    # A0
    movsd %xmm2, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, -496(%rbp)   # A1
    movsd %xmm2, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, -504(%rbp)   # A2
    movsd %xmm2, %xmm12
    mulsd %xmm5, %xmm12
    movsd %xmm12, -512(%rbp)   # A3
    # A4
    movsd %xmm3, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm4, %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm5, %xmm13
    mulsd %xmm5, %xmm13
    addsd %xmm12, %xmm13
    mulsd %xmm2, %xmm13
    mulsd -136(%rbp), %xmm13
    addsd %xmm6, %xmm13
    movsd %xmm13, -520(%rbp)   # A4

    # consB
    movsd %xmm7, -528(%rbp)    # B0
    movsd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, -536(%rbp)   # B1
    movsd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, -544(%rbp)   # B2
    movsd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, -552(%rbp)   # B3
    # B4
    movsd %xmm8, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm9, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm12, %xmm13
    mulsd %xmm7, %xmm13
    mulsd -136(%rbp), %xmm13
    addsd %xmm11, %xmm13
    movsd %xmm13, -560(%rbp)   # B4

    # add nu*(A-B) to flux
    movsd -480(%rbp), %xmm0    # nu
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax

    movsd -488(%rbp), %xmm1
    subsd -528(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rax)

    movsd -496(%rbp), %xmm1
    subsd -536(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 8(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)

    movsd -504(%rbp), %xmm1
    subsd -544(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 16(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%rax)

    movsd -512(%rbp), %xmm1
    subsd -552(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 24(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%rax)

    movsd -520(%rbp), %xmm1
    subsd -560(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%rax)

.visc_done:
    incq %r10
    jmp .flux_loop

.flux_done:
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size ni_faceflux, .-ni_faceflux
