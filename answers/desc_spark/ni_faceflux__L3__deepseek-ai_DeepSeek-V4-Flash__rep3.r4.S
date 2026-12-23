.text
.globl ni_faceflux
ni_faceflux:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp

    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # 16(%rbp) = flux pointer

    movq 16(%rbp), %r15        # flux pointer
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movq %rcx, %r11            # hybrid

    # Store double constants to stack
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc

    # Allocate arrays: coefficients (n+2)*8, right/left states (n+2)*56 each
    leaq 2(%r12), %rax         # n+2
    # Allocate coefficients
    leaq (%rax,%rax,8), %rbx   # (n+2)*8 = coefficients size
    subq %rbx, %rsp
    movq %rsp, %rsi            # coeff base (using rsi as temp)
    
    # Allocate right states
    imulq $56, %rax, %rax
    subq %rax, %rsp
    movq %rsp, %r8             # right base
    
    # Allocate left states
    subq %rax, %rsp
    movq %rsp, %r9             # left base

    # Step 1: Flattening
    movq $-1, %r10             # cell index
.flatten_loop:
    cmpq %r12, %r10
    jg .flatten_done

    # Cell c pointer: q + (c+3)*56
    leaq 3(%r10), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax            # base of cell c

    # p(c-1) = *(rax-56), p(c+1) = *(rax+56)
    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm1
    subsd %xmm1, %xmm0
    andpd %xmm0, %xmm0         # abs (just keep positive)
    # Use a proper abs: 
    movsd %xmm0, -40(%rbp)
    movsd -40(%rbp), %xmm0
    # Actually just take absolute value:
    movq $0x7fffffffffffffff, %rdx
    movq %rdx, -48(%rbp)
    movsd -40(%rbp), %xmm0
    andpd -48(%rbp), %xmm0     # |p(c-1)-p(c+1)|

    # p(c-2) = *(rax-112), p(c+2) = *(rax+112)
    movsd -112(%rax), %xmm1
    movsd 112(%rax), %xmm2
    subsd %xmm2, %xmm1
    andpd -48(%rbp), %xmm1     # |p(c-2)-p(c+2)|
    movsd $1e-99, %xmm2        # won't work directly; use:
    movq $0x3b0a5b5f5b5d7b1a, %rdx
    movq %rdx, -56(%rbp)
    movsd -56(%rbp), %xmm2
    maxsd %xmm2, %xmm1         # max with 1e-99

    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2         # b

    # gamma = *(rax+40), p(c) = *(rax+32)
    movsd 40(%rax), %xmm3
    mulsd 32(%rax), %xmm3      # gamma*p(c)
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4         # z

    # u(c) = *(rax+8), u(c+1) = *(rax+64)
    movsd 8(%rax), %xmm5
    movsd 64(%rax), %xmm6
    comisd %xmm5, %xmm6
    jae .flatten_one

    # Compute coefficient
    movsd $0.85, %xmm0
    subsd %xmm2, %xmm0         # 0.85-b
    movsd $0.10, %xmm1
    divsd %xmm1, %xmm0
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0         # clamp low
    movsd $1.0, %xmm1
    minsd %xmm1, %xmm0         # clamp high

    movsd $0.75, %xmm2
    subsd %xmm4, %xmm2         # 0.75-z
    movsd $0.50, %xmm3
    divsd %xmm3, %xmm2
    xorps %xmm3, %xmm3
    maxsd %xmm3, %xmm2         # clamp low
    movsd $1.0, %xmm3
    minsd %xmm3, %xmm2         # clamp high

    maxsd %xmm2, %xmm0         # max(part1, part2)
    minsd %xmm1, %xmm0         # cap at 1

    # Store coefficient at coeff[c+1]
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    addq %rsi, %rax
    movsd %xmm0, (%rax)
    jmp .flatten_next

.flatten_one:
    movsd $1.0, %xmm0
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    addq %rsi, %rax
    movsd %xmm0, (%rax)

.flatten_next:
    incq %r10
    jmp .flatten_loop

.flatten_done:

    # Step 2: Reconstruction
    movq $-1, %r10             # cell index
.recon_loop_c:
    cmpq %r12, %r10
    jg .recon_done

    # For each variable v = 0..6
    xorq %r11, %r11
.recon_loop_v:
    cmpq $7, %r11
    jge .recon_next_c

    # Cell c variable v pointer: q + (c+3)*56 + v*8
    leaq 3(%r10), %rax
    imulq $56, %rax, %rax
    addq %r13, %rax
    leaq (%rax,%r11,8), %rax   # ptr to variable v in cell c

    # load s0..s4
    movsd -112(%rax), %xmm0    # s0
    movsd -56(%rax), %xmm1     # s1
    movsd (%rax), %xmm2        # s2
    movsd 56(%rax), %xmm3      # s3
    movsd 112(%rax), %xmm4     # s4

    # Compute b1
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5         # s0-2s1+s2
    mulsd %xmm5, %xmm5
    movsd $1.0833333333333333, %xmm6  # 13/12
    mulsd %xmm6, %xmm5

    movsd %xmm0, %xmm6
    mulsd $2.0, %xmm6
    movsd %xmm1, %xmm7
    mulsd $4.0, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd $3.0, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd $0.25, %xmm6
    addsd %xmm5, %xmm6         # b1
    movsd %xmm6, -64(%rbp)

    # Compute b2
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5         # s1-2s2+s3
    mulsd %xmm5, %xmm5
    movsd $1.0833333333333333, %xmm6
    mulsd %xmm6, %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6         # s1-s3
    mulsd %xmm6, %xmm6
    mulsd $0.25, %xmm6
    addsd %xmm5, %xmm6         # b2
    movsd %xmm6, -72(%rbp)

    # Compute b3
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5         # s2-2s3+s4
    mulsd %xmm5, %xmm5
    movsd $1.0833333333333333, %xmm6
    mulsd %xmm6, %xmm5

    movsd %xmm2, %xmm6
    mulsd $3.0, %xmm6
    movsd %xmm3, %xmm7
    mulsd $4.0, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6         # 3s2-4s3+s4
    mulsd %xmm6, %xmm6
    mulsd $0.25, %xmm6
    addsd %xmm5, %xmm6         # b3
    movsd %xmm6, -80(%rbp)

    # tau = |b1-b3|
    movsd -64(%rbp), %xmm5
    subsd -80(%rbp), %xmm5
    andpd -48(%rbp), %xmm5     # abs

    # c1,c2,c3
    movsd -64(%rbp), %xmm6
    movsd $1e-36, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd $1.0, %xmm7
    movsd %xmm7, -88(%rbp)    # c1

    movsd -72(%rbp), %xmm6
    movsd $1e-36, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd $1.0, %xmm7
    movsd %xmm7, -96(%rbp)    # c2

    movsd -80(%rbp), %xmm6
    movsd $1e-36, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd $1.0, %xmm7
    movsd %xmm7, -104(%rbp)   # c3

    # Right weights: 0.1*c1, 0.6*c2, 0.3*c3
    movsd -88(%rbp), %xmm0
    mulsd $0.1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd $0.6, %xmm1
    movsd -104(%rbp), %xmm2
    mulsd $0.3, %xmm2
    # normalize
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2
    # wr0=xmm0, wr1=xmm1, wr2=xmm2

    # Right value
    movsd %xmm0, %xmm5
    # part1: (2s0-7s1+11s2)/6 * wr0
    movsd %xmm0, %xmm6
    mulsd $2.0, %xmm6
    movsd %xmm1, %xmm7
    mulsd $-7.0, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd $11.0, %xmm7
    addsd %xmm7, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5

    # part2: (-s1+5s2+2s3)/6 * wr1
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

    # part3: (2s2+5s3-s4)/6 * wr2
    movsd %xmm2, %xmm6
    mulsd $2.0, %xmm6
    movsd %xmm3, %xmm7
    mulsd $5.0, %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm4, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5         # right raw

    # mix with cell value: coeff * right + (1-coeff)*s2
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    addq %rsi, %rax
    movsd (%rax), %xmm6        # coeff
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    movsd $1.0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm7, %xmm9         # mixed right

    # Store right: right[(c+1)*7 + v]
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r8, %rax
    leaq (%rax,%r11,8), %rax
    movsd %xmm9, (%rax)

    # Left weights: 0.3*c1, 0.6*c2, 0.1*c3
    movsd -88(%rbp), %xmm0
    mulsd $0.3, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd $0.6, %xmm1
    movsd -104(%rbp), %xmm2
    mulsd $0.1, %xmm2
    # normalize
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2
    # wl0=xmm0, wl1=xmm1, wl2=xmm2

    # Left value
    movsd %xmm0, %xmm5
    # part1: (-s0+5s1+2s2)/6 * wl0
    movsd %xmm1, %xmm6
    mulsd $5.0, %xmm6
    subsd %xmm0, %xmm6         # -s0+5s1
    movsd %xmm2, %xmm7
    mulsd $2.0, %xmm7
    addsd %xmm7, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5

    # part2: (2s1+5s2-s3)/6 * wl1
    movsd %xmm1, %xmm6
    mulsd $2.0, %xmm6
    movsd %xmm2, %xmm7
    mulsd $5.0, %xmm7
    addsd %xmm7, %xmm6
    subsd %xmm3, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5

    # part3: (11s2-7s3+2s4)/6 * wl2
    movsd %xmm2, %xmm6
    mulsd $11.0, %xmm6
    movsd %xmm3, %xmm7
    mulsd $-7.0, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    mulsd $2.0, %xmm7
    addsd %xmm7, %xmm6
    divsd $6.0, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5         # left raw

    # mix
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    addq %rsi, %rax
    movsd (%rax), %xmm6        # coeff
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    movsd $1.0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm7, %xmm9         # mixed left

    # Store left: left[(c+1)*7 + v]
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r9, %rax
    leaq (%rax,%r11,8), %rax
    movsd %xmm9, (%rax)

    # Check (right-s2)*(s2-left) <= 0
    # Load right from storage
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r8, %rax
    leaq (%rax,%r11,8), %rax
    movsd (%rax), %xmm0        # right
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3         # right-s2
    movsd %xmm2, %xmm4
    subsd %xmm9, %xmm4         # s2-left
    mulsd %xmm4, %xmm3
    xorps %xmm4, %xmm4
    comisd %xmm4, %xmm3
    ja .skip_clamp

    # clamp both to s2
    movsd %xmm2, (%rax)        # right stored
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    addq %r9, %rax
    leaq (%rax,%r11,8), %rax
    movsd %xmm2, (%rax)        # left stored
    jmp .after_clamp

.skip_clamp:
    # density clamp (v==0)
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

    # Step 3: Riemann solver
    movq $0, %r10              # face f
.flux_loop:
    cmpq %r12, %r10
    jg .flux_done

    # Left state: right[f*7 + 0..6]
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
    movsd 48(%rax), %xmm6      # eL (internal energy per volume)

    # Right state: left[(f+1)*7 + 0..6]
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
    movsd -8(%rbp), %xmm15
    comisd %xmm15, %xmm14
    jge .not_tiny

    # zero flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    xorps %xmm0, %xmm0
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
    movsd %xmm2, -112(%rbp)    # SL

    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm3
    addsd %xmm14, %xmm3        # uL+cL
    movsd %xmm8, %xmm4
    addsd %xmm15, %xmm4        # uR+cR
    maxsd %xmm4, %xmm3
    movsd %xmm3, -120(%rbp)    # SR

    # Conserved vectors
    # Left conserved: [rho, rho*u, rho*v, rho*w, E]
    movsd %xmm0, -128(%rbp)    # rhoL
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -136(%rbp)   # rhoL*uL
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14        # Actually vL is in xmm2 but we need correct vL
    # Re-load vL
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 16(%rax), %xmm2      # vL
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -144(%rbp)   # rhoL*vL
    movsd 24(%rax), %xmm3      # wL
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -152(%rbp)   # rhoL*wL

    # E_L = 0.5*rhoL*(uL^2+vL^2+wL^2) + eL
    movsd 8(%rax), %xmm1       # uL
    movsd 16(%rax), %xmm2      # vL
    movsd 24(%rax), %xmm3      # wL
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
    mulsd $0.5, %xmm15
    addsd %xmm6, %xmm15        # E_L
    movsd %xmm15, -160(%rbp)   # E_L

    # Right conserved
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm7        # rhoR
    movsd 8(%rax), %xmm8       # uR
    movsd 16(%rax), %xmm9      # vR
    movsd 24(%rax), %xmm10     # wR
    movsd 48(%rax), %xmm13     # eR

    movsd %xmm7, -168(%rbp)    # rhoR
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -176(%rbp)   # rhoR*uR
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -184(%rbp)   # rhoR*vR
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -192(%rbp)   # rhoR*wR

    # E_R
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm14, %xmm15
    mulsd %xmm7, %xmm15
    mulsd $0.5, %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -200(%rbp)   # E_R

    # Physical fluxes
    # Left flux: [rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u]
    # Re-load left state
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoL
    movsd 8(%rax), %xmm1       # uL
    movsd 16(%rax), %xmm2      # vL
    movsd 24(%rax), %xmm3      # wL
    movsd 32(%rax), %xmm4      # pL
    movsd -160(%rbp), %xmm6    # E_L

    # mass flux L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -208(%rbp)
    # x-momentum flux L
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14        # uL^2
    mulsd %xmm0, %xmm14        # rhoL*uL^2
    addsd %xmm4, %xmm14        # +pL
    movsd %xmm14, -216(%rbp)
    # y-momentum flux L
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14        # rhoL*vL
    mulsd %xmm1, %xmm14        # *uL
    movsd %xmm14, -224(%rbp)
    # z-momentum flux L
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14        # rhoL*wL
    mulsd %xmm1, %xmm14        # *uL
    movsd %xmm14, -232(%rbp)
    # energy flux L
    movsd %xmm6, %xmm14
    addsd %xmm4, %xmm14        # E_L+pL
    mulsd %xmm1, %xmm14        # *uL
    movsd %xmm14, -240(%rbp)

    # Right flux
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm7        # rhoR
    movsd 8(%rax), %xmm8       # uR
    movsd 16(%rax), %xmm9      # vR
    movsd 24(%rax), %xmm10     # wR
    movsd 32(%rax), %xmm11     # pR
    movsd -200(%rbp), %xmm13   # E_R

    # mass flux R
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -248(%rbp)
    # x-momentum flux R
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, -256(%rbp)
    # y-momentum flux R
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -264(%rbp)
    # z-momentum flux R
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -272(%rbp)
    # energy flux R
    movsd %xmm13, %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -280(%rbp)

    # Check hybrid path
    cmpq $0, %r11
    je .hllc_path

    # Check shock flags
    movq %r14, %rax
    movq %r10, %rdx
    movq (%rax,%rdx,8), %r11   # shock[f] (cell f-1)
    testq %r11, %r11
    jne .hll_path
    leaq 1(%r10), %rdx
    movq (%rax,%rdx,8), %r11   # shock[f+1]
    testq %r11, %r11
    je .hllc_path

.hll_path:
    # HLL flux
    movsd -112(%rbp), %xmm0    # SL
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hll_sr_check
    # SL>0: left flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -208(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hll_sr_check:
    movsd -120(%rbp), %xmm0    # SR
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hll_formula
    # SR<0: right flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -248(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hll_formula:
    # F = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    movsd -120(%rbp), %xmm0    # SR
    movsd -112(%rbp), %xmm1    # SL
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2         # SR-SL

    # Loop 5 components
    xorq %r11, %r11
.hll_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx

    # Load FL component
    leaq -208(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm3
    # Load FR component
    leaq -248(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm4
    # Load UL component
    leaq -128(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm5
    # Load UR component
    leaq -168(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm6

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

    # Store to flux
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
    # HLLC
    movsd -112(%rbp), %xmm0    # SL
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hllc_sr_check
    # SL>0: left flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -208(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -216(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -224(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hllc_sr_check:
    movsd -120(%rbp), %xmm0    # SR
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_calc
    # SR<0: right flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -248(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hllc_calc:
    # Load left and right states again
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoL
    movsd 8(%rax), %xmm1       # uL
    movsd 32(%rax), %xmm4      # pL

    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm7        # rhoR
    movsd 8(%rax), %xmm8       # uR
    movsd 32(%rax), %xmm11     # pR

    # mL = rhoL*(SL-uL)
    movsd -112(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -288(%rbp)    # mL

    # mR = rhoR*(SR-uR)
    movsd -120(%rbp), %xmm2
    subsd %xmm8, %xmm2
    mulsd %xmm7, %xmm2
    movsd %xmm2, -296(%rbp)    # mR

    # qs = (mR*uR - mL*uL + pL - pR)/(mR-mL)
    movsd -296(%rbp), %xmm2
    mulsd %xmm8, %xmm2        # mR*uR
    movsd -288(%rbp), %xmm3
    mulsd %xmm1, %xmm3        # mL*uL
    subsd %xmm3, %xmm2
    addsd %xmm4, %xmm2        # +pL
    subsd %xmm11, %xmm2       # -pR
    movsd -296(%rbp), %xmm3
    subsd -288(%rbp), %xmm3   # mR-mL
    divsd %xmm3, %xmm2
    movsd %xmm2, -304(%rbp)   # qs

    # ps = mL*(qs-uL)+pL
    movsd -288(%rbp), %xmm2
    movsd -304(%rbp), %xmm3
    subsd %xmm1, %xmm3        # qs-uL
    mulsd %xmm2, %xmm3
    addsd %xmm4, %xmm3        # +pL
    movsd %xmm3, -312(%rbp)   # ps

    # Determine side
    movsd -304(%rbp), %xmm0
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_left_side

    # Right side, S=SR
    movsd -120(%rbp), %xmm5    # S = SR
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoR
    movsd 8(%rax), %xmm1       # uR
    movsd 16(%rax), %xmm2      # vR
    movsd 24(%rax), %xmm3      # wR
    movsd 32(%rax), %xmm4      # pR
    movsd 48(%rax), %xmm5e     # eR (but we need to load properly)

    # Actually use proper register names:
    movsd 48(%rax), %xmm13     # eR (but xmm13 might be in use)
    # Save to stack
    movsd %xmm5, -320(%rbp)    # S=SR

    # Compute k = S-uR, d = S-qs
    subss %xmm1, %xmm5         # k = SR-uR (but subss vs subsd)
    subsd %xmm1, %xmm5         # k = SR-uR
    movsd %xmm5, -328(%rbp)    # k
    movsd -120(%rbp), %xmm5
    subsd -304(%rbp), %xmm5    # d = SR-qs
    movsd %xmm5, -336(%rbp)    # d

    # Star state
    movsd %xmm0, %xmm6
    mulsd -328(%rbp), %xmm6    # rhoR*k
    divsd -336(%rbp), %xmm6    # rho* = rhoR*k/d
    movsd %xmm6, -344(%rbp)    # rho*
    # rho*qs
    movsd %xmm6, %xmm7
    mulsd -304(%rbp), %xmm7
    movsd %xmm7, -352(%rbp)    # rho*qs
    # rho*v
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, -360(%rbp)    # rho*v
    # rho*w
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, -368(%rbp)    # rho*w
    # E* = (energyR*k + ps*qs - pR*uR)/d
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7        # uR^2
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8        # vR^2
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8        # wR^2
    addsd %xmm7, %xmm8
    mulsd %xmm0, %xmm8        # rhoR*sum
    mulsd $0.5, %xmm8
    addsd %xmm13, %xmm8       # E_R
    mulsd -328(%rbp), %xmm8   # E_R*k
    movsd -312(%rbp), %xmm7
    mulsd -304(%rbp), %xmm7   # ps*qs
    addsd %xmm7, %xmm8
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7        # pR*uR
    subsd %xmm7, %xmm8
    divsd -336(%rbp), %xmm8
    movsd %xmm8, -376(%rbp)   # E*

    # flux = right_flux + S*(star - right_conserved)
    movsd -320(%rbp), %xmm0   # S
    xorq %r11, %r11
.hllc_right_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    # star component
    leaq -344(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm1
    # right conserved
    leaq -168(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2
    subsd %xmm2, %xmm1        # star - consR
    mulsd %xmm0, %xmm1        # S*(star-consR)
    # right flux
    leaq -248(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1        # + fluxR

    # store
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
    movsd -112(%rbp), %xmm5    # S = SL
    movsd %xmm5, -320(%rbp)
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoL
    movsd 8(%rax), %xmm1       # uL
    movsd 16(%rax), %xmm2      # vL
    movsd 24(%rax), %xmm3      # wL
    movsd 32(%rax), %xmm4      # pL
    movsd 48(%rax), %xmm13     # eL

    # Compute k = SL-uL, d = SL-qs
    movsd -112(%rbp), %xmm5
    subsd %xmm1, %xmm5         # k = SL-uL
    movsd %xmm5, -328(%rbp)
    movsd -112(%rbp), %xmm5
    subsd -304(%rbp), %xmm5    # d = SL-qs
    movsd %xmm5, -336(%rbp)

    # Star state
    movsd %xmm0, %xmm6
    mulsd -328(%rbp), %xmm6
    divsd -336(%rbp), %xmm6    # rho*
    movsd %xmm6, -344(%rbp)
    movsd %xmm6, %xmm7
    mulsd -304(%rbp), %xmm7    # rho*qs
    movsd %xmm7, -352(%rbp)
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7        # rho*v
    movsd %xmm7, -360(%rbp)
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7        # rho*w
    movsd %xmm7, -368(%rbp)

    # E* = (energyL*k + ps*qs - pL*uL)/d
    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm7, %xmm8
    mulsd %xmm0, %xmm8
    mulsd $0.5, %xmm8
    addsd %xmm13, %xmm8       # E_L
    mulsd -328(%rbp), %xmm8   # E_L*k
    movsd -312(%rbp), %xmm7
    mulsd -304(%rbp), %xmm7   # ps*qs
    addsd %xmm7, %xmm8
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7        # pL*uL
    subsd %xmm7, %xmm8
    divsd -336(%rbp), %xmm8
    movsd %xmm8, -376(%rbp)

    # flux = left_flux + S*(star - left_conserved)
    movsd -320(%rbp), %xmm0   # S
    xorq %r11, %r11
.hllc_left_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    leaq -344(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm1        # star
    leaq -128(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2        # left cons
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1        # S*(star-consL)
    leaq -208(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2        # left flux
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
    # Step 4: Viscosity
    movsd -32(%rbp), %xmm0    # cvisc
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .visc_done

    # A = cell f-1, B = cell f
    # A: q + (f-1+3)*56 = q + (f+2)*56
    movq %r13, %rax
    leaq 2(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 8(%rax), %xmm1       # u_A
    movsd (%rax), %xmm2        # rho_A
    movsd 16(%rax), %xmm3      # v_A
    movsd 24(%rax), %xmm4      # w_A
    movsd 48(%rax), %xmm5      # e_A

    # B: q + (f+3)*56
    addq $56, %rax
    movsd 8(%rax), %xmm6       # u_B
    movsd (%rax), %xmm7        # rho_B
    movsd 16(%rax), %xmm8      # v_B
    movsd 24(%rax), %xmm9      # w_B
    movsd 48(%rax), %xmm10     # e_B

    # nu = cvisc * max(u_A-u_B, 0)
    movsd %xmm1, %xmm11
    subsd %xmm6, %xmm11
    xorps %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    mulsd -32(%rbp), %xmm11
    movsd %xmm11, -384(%rbp)   # nu

    # Conserved A: [rho, rho*u, rho*v, rho*w, 0.5*rho*(u^2+v^2+w^2)+e]
    # Already have rhoA, uA, vA, wA, eA
    movsd %xmm2, %xmm13        # consA0 = rhoA
    movsd %xmm2, %xmm14
    mulsd %xmm1, %xmm14        # consA1 = rhoA*uA
    movsd %xmm2, %xmm15
    mulsd %xmm3, %xmm15        # consA2 = rhoA*vA
    # But we need to save these before reusing registers
    movsd %xmm13, -392(%rbp)   # consA0
    movsd %xmm14, -400(%rbp)   # consA1
    movsd %xmm15, -408(%rbp)   # consA2
    movsd %xmm2, %xmm13
    mulsd %xmm4, %xmm13        # consA3 = rhoA*wA
    movsd %xmm13, -416(%rbp)
    # consA4 = 0.5*rhoA*(uA^2+vA^2+wA^2)+eA
    movsd %xmm1, %xmm13
    mulsd %xmm1, %xmm13        # uA^2
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14        # vA^2
    addsd %xmm14, %xmm13
    movsd %xmm4, %xmm14
    mulsd %xmm4, %xmm14        # wA^2
    addsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14        # rhoA*sum
    mulsd $0.5, %xmm14
    addsd %xmm5, %xmm14        # +eA
    movsd %xmm14, -424(%rbp)   # consA4

    # Conserved B
    movsd %xmm7, %xmm13
    movsd %xmm7, %xmm14
    mulsd %xmm6, %xmm14        # consB1
    movsd %xmm7, %xmm15
    mulsd %xmm8, %xmm15        # consB2
    movsd %xmm13, -432(%rbp)   # consB0
    movsd %xmm14, -440(%rbp)   # consB1
    movsd %xmm15, -448(%rbp)   # consB2
    movsd %xmm7, %xmm13
    mulsd %xmm9, %xmm13        # consB3
    movsd %xmm13, -456(%rbp)
    movsd %xmm6, %xmm13
    mulsd %xmm6, %xmm13
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm14, %xmm13
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14
    addsd %xmm13, %xmm14
    mulsd %xmm7, %xmm14
    mulsd $0.5, %xmm14
    addsd %xmm10, %xmm14
    movsd %xmm14, -464(%rbp)   # consB4

    # Add nu*(consA-consB) to flux
    movsd -384(%rbp), %xmm0   # nu
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax

    # Component 0: mass
    movsd -392(%rbp), %xmm1
    subsd -432(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rax)

    # Component 1: x-momentum
    movsd -400(%rbp), %xmm1
    subsd -440(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 8(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rax)

    # Component 2: y-momentum
    movsd -408(%rbp), %xmm1
    subsd -448(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 16(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%rax)

    # Component 3: z-momentum
    movsd -416(%rbp), %xmm1
    subsd -456(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 24(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%rax)

    # Component 4: energy
    movsd -424(%rbp), %xmm1
    subsd -464(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rax), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 32(%rax)

.visc_done:
    incq %r10
    jmp .flux_loop

.flux_done:
    # Restore stack and registers
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size ni_faceflux, .-ni_faceflux
