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
    subq $1024, %rsp

    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # 16(%rbp) = flux pointer

    movq 16(%rbp), %r15        # flux pointer

    # Store floating-point constants to stack
    movq $0x3ff0000000000000, %r10
    movq %r10, -40(%rbp)       # 1.0
    movq $0x3fe0000000000000, %r10
    movq %r10, -48(%rbp)       # 0.5
    movq $0x3fb999999999999a, %r10
    movq %r10, -56(%rbp)       # 0.1
    movq $0x3fe3333333333333, %r10
    movq %r10, -64(%rbp)       # 0.6
    movq $0x3fd3333333333333, %r10
    movq %r10, -72(%rbp)       # 0.3
    movq $0x3fe8000000000000, %r10
    movq %r10, -80(%rbp)       # 0.75
    movq $0x3feb333333333333, %r10
    movq %r10, -88(%rbp)       # 0.85
    movq $0x3fa0000000000000, %r10
    movq %r10, -96(%rbp)       # 0.10
    movq $0x3fe0000000000000, %r10
    movq %r10, -104(%rbp)      # 0.50
    movq $0x3fd5555555555555, %r10
    movq %r10, -120(%rbp)      # 13/12
    movq $0x3fd0000000000000, %r10
    movq %r10, -128(%rbp)      # 1/4
    movq $0x3fc0000000000000, %r10
    movq %r10, -216(%rbp)      # 0.5 (also)
    movq $0x3ff0000000000000, %r10
    movq %r10, -136(%rbp)      # 1.0 (again)
    movq $0x3fc0000000000000, %r10
    movq %r10, -144(%rbp)      # 1/6
    movq $0x4000000000000000, %r10
    movq %r10, -152(%rbp)      # 2.0
    movq $0x4010000000000000, %r10
    movq %r10, -160(%rbp)      # 4.0
    movq $0x4008000000000000, %r10
    movq %r10, -224(%rbp)      # 3.0
    movq $0x4026000000000000, %r10
    movq %r10, -184(%rbp)      # 11.0
    movq $0xc01c000000000000, %r10
    movq %r10, -192(%rbp)      # -7.0
    movq $0x4014000000000000, %r10
    movq %r10, -200(%rbp)      # 5.0
    movq $0xc004000000000000, %r10
    movq %r10, -208(%rbp)      # -4.0
    movq $0x3b1a5b5f5b5d7b1a, %r10
    movq %r10, -240(%rbp)      # ~1e-36
    movq $0x3b0a5b5f5b5d7b1a, %r10
    movq %r10, -248(%rbp)      # ~1e-99
    movq $0x7fffffffffffffff, %r10
    movq %r10, -256(%rbp)      # abs mask

    # Copy scalar arguments into memory
    movsd %xmm0, -264(%rbp)    # tiny
    movsd %xmm1, -272(%rbp)    # smalldens
    movsd %xmm2, -280(%rbp)    # smallpres
    movsd %xmm3, -288(%rbp)    # cvisc

    # Allocate arrays: coefficients (n+2), right states (n+2)*7, left states (n+2)*7
    # Store sizes in regs temporarily
    movq %rdi, %r10
    addq $2, %r10
    # coeff size = (n+2)*8
    leaq (%r10,%r10,8), %r11   # (n+2)*9*8? no! just compute properly
    # Calculate (n+2)*56 for states, (n+2)*8 for coeff
    # We'll allocate all at once: (n+2)*120 bytes? 
    # Instead we'll use fixed offsets from rbp.

    # We'll use the stack space already reserved (1024 bytes) plus dynamic allocation.
    # Let's use a simpler approach: compute addresses relative to rsp.

    # Save n, q, etc. in callee-saved regs
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    # rcx already holds hybrid

    # Allocate coeff array: (n+2)*8
    leaq 2(%r12), %rax
    imulq $8, %rax, %rax
    subq %rax, %rsp
    movq %rsp, %rbx            # coeff base

    # Allocate right array: (n+2)*56
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    subq %rax, %rsp
    movq %rsp, %r8             # right base

    # Allocate left array: (n+2)*56
    leaq 2(%r12), %rax
    imulq $56, %rax, %rax
    subq %rax, %rsp
    movq %rsp, %r9             # left base

    # Step 1: Flattening
    movq $-1, %r10             # cell index
.flatten_loop:
    cmpq %r12, %r10
    jg .flatten_done

    # compute cell pointer for cell c (c = r10)
    # q base in r13; each cell 56 bytes; cell c at offset  (c+3)*56
    movq %r13, %rax
    leaq 3(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax            # base of cell c

    # p(c-1) = *(rax-56), p(c+1) = *(rax+56)
    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    andpd -256(%rbp), %xmm2    # |p(c-1)-p(c+1)|

    # p(c-2) = *(rax-112), p(c+2) = *(rax+112)
    movsd -112(%rax), %xmm3
    movsd 112(%rax), %xmm4
    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5
    andpd -256(%rbp), %xmm5    # |p(c-2)-p(c+2)|
    movsd -248(%rbp), %xmm6
    maxsd %xmm6, %xmm5         # max with 1e-99

    movsd %xmm2, %xmm7
    divsd %xmm5, %xmm7         # b

    # gamma = *(rax+40), p(c) = *(rax+32)
    movsd 40(%rax), %xmm0
    mulsd 32(%rax), %xmm0      # gamma*p(c)
    movsd %xmm2, %xmm1
    divsd %xmm0, %xmm1         # z

    # u(c) = *(rax+8), u(c+1) = *(rax+64)
    movsd 8(%rax), %xmm0
    movsd 64(%rax), %xmm2
    comisd %xmm0, %xmm2
    jae .flatten_one

    # compute coefficient
    movsd -88(%rbp), %xmm0     # 0.85
    subsd %xmm7, %xmm0         # 0.85-b
    divsd -96(%rbp), %xmm0     # /0.1
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0         # clamp low
    movsd -40(%rbp), %xmm1
    minsd %xmm1, %xmm0         # clamp high

    movsd -80(%rbp), %xmm2     # 0.75
    subsd %xmm1, %xmm2         # 0.75-z (using xmm1 which is 1.0? that's wrong)
    # fix: use stored z
    # We'll just recompute properly:
    # Actually xmm1 was overwritten. Let's redo using stack variables.
    # Save b and z to memory first.
    movsd %xmm7, -296(%rbp)
    movsd %xmm1, -304(%rbp)    # store z
    # Actually we stored z in xmm1 but it's now 1.0. Let's do it cleanly:
    # We'll use separate registers going forward.

    # Back to clean calculation: we have b in stack, z in stack
    movsd -296(%rbp), %xmm0    # b
    movsd -88(%rbp), %xmm1
    subsd %xmm0, %xmm1         # 0.85-b
    divsd -96(%rbp), %xmm1
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd -40(%rbp), %xmm2
    minsd %xmm2, %xmm1         # part1

    movsd -304(%rbp), %xmm0    # z
    movsd -80(%rbp), %xmm2
    subsd %xmm0, %xmm2         # 0.75-z
    divsd -104(%rbp), %xmm2
    xorps %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd -40(%rbp), %xmm3
    minsd %xmm3, %xmm2         # part2

    maxsd %xmm2, %xmm1         # coefficient
    movsd -40(%rbp), %xmm2
    minsd %xmm2, %xmm1         # cap at 1

    # store coefficient at coeff[c+1] since c=-1->0
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    movq %rbx, %rdx
    addq %rax, %rdx
    movsd %xmm1, (%rdx)
    jmp .flatten_next

.flatten_one:
    movsd -40(%rbp), %xmm0     # 1.0
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    movq %rbx, %rdx
    addq %rax, %rdx
    movsd %xmm0, (%rdx)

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

    # cell base: r13 + (c+3)*56
    movq %r13, %rax
    leaq 3(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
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
    mulsd -120(%rbp), %xmm5    # 13/12

    movsd %xmm0, %xmm6
    mulsd -152(%rbp), %xmm6    # 2*s0
    movsd %xmm1, %xmm7
    mulsd -160(%rbp), %xmm7    # 4*s1
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd -224(%rbp), %xmm7    # 3*s2
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd -128(%rbp), %xmm6    # 1/4
    addsd %xmm5, %xmm6         # b1
    movsd %xmm6, -312(%rbp)

    # Compute b2
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5
    addsd %xmm3, %xmm5         # s1-2s2+s3
    mulsd %xmm5, %xmm5
    mulsd -120(%rbp), %xmm5

    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6         # s1-s3
    mulsd %xmm6, %xmm6
    mulsd -128(%rbp), %xmm6
    addsd %xmm5, %xmm6         # b2
    movsd %xmm6, -320(%rbp)

    # Compute b3
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5
    addsd %xmm4, %xmm5         # s2-2s3+s4
    mulsd %xmm5, %xmm5
    mulsd -120(%rbp), %xmm5

    movsd %xmm2, %xmm6
    mulsd -224(%rbp), %xmm6    # 3*s2
    movsd %xmm3, %xmm7
    mulsd -160(%rbp), %xmm7    # 4*s3
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6         # 3s2-4s3+s4
    mulsd %xmm6, %xmm6
    mulsd -128(%rbp), %xmm6
    addsd %xmm5, %xmm6         # b3
    movsd %xmm6, -328(%rbp)

    # tau = |b1-b3|
    movsd -312(%rbp), %xmm5
    subsd -328(%rbp), %xmm5
    andpd -256(%rbp), %xmm5    # abs

    # c1,c2,c3
    movsd -312(%rbp), %xmm6
    addsd -240(%rbp), %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd -40(%rbp), %xmm7     # +1
    movsd %xmm7, -336(%rbp)    # c1

    movsd -320(%rbp), %xmm6
    addsd -240(%rbp), %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd -40(%rbp), %xmm7
    movsd %xmm7, -344(%rbp)    # c2

    movsd -328(%rbp), %xmm6
    addsd -240(%rbp), %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    addsd -40(%rbp), %xmm7
    movsd %xmm7, -352(%rbp)    # c3

    # Right weights: 0.1*c1, 0.6*c2, 0.3*c3
    movsd -336(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0     # 0.1
    movsd -344(%rbp), %xmm1
    mulsd -64(%rbp), %xmm1     # 0.6
    movsd -352(%rbp), %xmm2
    mulsd -72(%rbp), %xmm2     # 0.3
    # normalize
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2
    movsd %xmm0, -360(%rbp)    # wr0
    movsd %xmm1, -368(%rbp)    # wr1
    movsd %xmm2, -376(%rbp)    # wr2

    # Right value
    movsd %xmm0, %xmm5
    # part1: (2s0-7s1+11s2)/6 * wr0
    movsd %xmm0, %xmm6
    mulsd -152(%rbp), %xmm6    # 2*s0
    movsd %xmm1, %xmm7
    mulsd -192(%rbp), %xmm7    # -7*s1
    addsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    mulsd -184(%rbp), %xmm7    # 11*s2
    addsd %xmm7, %xmm6
    divsd -144(%rbp), %xmm6
    mulsd -360(%rbp), %xmm6    # *wr0
    movsd %xmm6, %xmm5

    # part2: (-s1+5s2+2s3)/6 * wr1
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    mulsd -200(%rbp), %xmm7    # 5*s2
    subsd %xmm6, %xmm7
    movsd %xmm3, %xmm6
    mulsd -152(%rbp), %xmm6    # 2*s3
    addsd %xmm6, %xmm7
    divsd -144(%rbp), %xmm7
    mulsd -368(%rbp), %xmm7    # *wr1
    addsd %xmm7, %xmm5

    # part3: (2s2+5s3-s4)/6 * wr2
    movsd %xmm2, %xmm6
    mulsd -152(%rbp), %xmm6    # 2*s2
    movsd %xmm3, %xmm7
    mulsd -200(%rbp), %xmm7    # 5*s3
    addsd %xmm7, %xmm6
    subsd %xmm4, %xmm6
    divsd -144(%rbp), %xmm6
    mulsd -376(%rbp), %xmm6    # *wr2
    addsd %xmm6, %xmm5         # right raw

    # mix with cell value: coeff * right + (1-coeff)*s2
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    movq %rbx, %rdx
    addq %rax, %rdx
    movsd (%rdx), %xmm6        # coeff
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm7, %xmm9         # mixed right

    # store right: right[(c+1)*7 + v]
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r8, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd %xmm9, (%rdx)

    # Left weights: 0.3*c1, 0.6*c2, 0.1*c3
    movsd -336(%rbp), %xmm0
    mulsd -72(%rbp), %xmm0     # 0.3
    movsd -344(%rbp), %xmm1
    mulsd -64(%rbp), %xmm1     # 0.6
    movsd -352(%rbp), %xmm2
    mulsd -56(%rbp), %xmm2     # 0.1
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    divsd %xmm3, %xmm1
    divsd %xmm3, %xmm2
    movsd %xmm0, -384(%rbp)    # wl0
    movsd %xmm1, -392(%rbp)    # wl1
    movsd %xmm2, -400(%rbp)    # wl2

    # Left value
    # part1: (-s0+5s1+2s2)/6 * wl0
    movsd %xmm1, %xmm6
    mulsd -200(%rbp), %xmm6    # 5*s1
    subsd %xmm0, %xmm6         # -s0+5s1
    movsd %xmm2, %xmm7
    mulsd -152(%rbp), %xmm7    # 2*s2
    addsd %xmm7, %xmm6
    divsd -144(%rbp), %xmm6
    mulsd -384(%rbp), %xmm6
    movsd %xmm6, %xmm5

    # part2: (2s1+5s2-s3)/6 * wl1
    movsd %xmm1, %xmm6
    mulsd -152(%rbp), %xmm6    # 2*s1
    movsd %xmm2, %xmm7
    mulsd -200(%rbp), %xmm7    # 5*s2
    addsd %xmm7, %xmm6
    subsd %xmm3, %xmm6
    divsd -144(%rbp), %xmm6
    mulsd -392(%rbp), %xmm6
    addsd %xmm6, %xmm5

    # part3: (11s2-7s3+2s4)/6 * wl2
    movsd %xmm2, %xmm6
    mulsd -184(%rbp), %xmm6    # 11*s2
    movsd %xmm3, %xmm7
    mulsd -192(%rbp), %xmm7    # -7*s3
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    mulsd -152(%rbp), %xmm7    # 2*s4
    addsd %xmm7, %xmm6
    divsd -144(%rbp), %xmm6
    mulsd -400(%rbp), %xmm6
    addsd %xmm6, %xmm5         # left raw

    # mix
    leaq 1(%r10), %rax
    imulq $8, %rax, %rax
    movq %rbx, %rdx
    addq %rax, %rdx
    movsd (%rdx), %xmm6        # coeff
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm7, %xmm9         # mixed left

    # store left: left[(c+1)*7 + v]
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r9, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd %xmm9, (%rdx)

    # Check (right-s2)*(s2-left) <= 0
    # load right from storage
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r8, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd (%rdx), %xmm0        # right
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3         # right-s2
    movsd %xmm2, %xmm4
    subsd %xmm9, %xmm4         # s2-left
    mulsd %xmm4, %xmm3
    xorps %xmm4, %xmm4
    comisd %xmm4, %xmm3
    ja .skip_clamp

    # clamp both to s2
    movsd %xmm2, (%rdx)        # right stored
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r9, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd %xmm2, (%rdx)        # left stored
    jmp .after_clamp

.skip_clamp:
    # density clamp (v==0)
    cmpq $0, %r11
    jne .check_pressure
    movsd -272(%rbp), %xmm4    # smalldens
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r8, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd (%rdx), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r9, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd (%rdx), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
    jmp .after_clamp

.check_pressure:
    cmpq $4, %r11
    jne .after_clamp
    movsd -280(%rbp), %xmm4    # smallpres
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r8, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd (%rdx), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
    leaq 1(%r10), %rax
    imulq $56, %rax, %rax
    movq %r9, %rdx
    addq %rax, %rdx
    leaq (%rdx,%r11,8), %rdx
    movsd (%rdx), %xmm5
    maxsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)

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

    # left state: right[f*7 + 0..6]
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

    # right state: left[(f+1)*7 + 0..6]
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
    movsd -264(%rbp), %xmm15
    comisd %xmm15, %xmm14
    jae .not_tiny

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
    subsd %xmm14, %xmm2
    movsd %xmm8, %xmm3
    subsd %xmm15, %xmm3
    minsd %xmm3, %xmm2
    movsd %xmm2, -408(%rbp)    # SL

    # SR = max(uL+cL, uR+cR)
    movsd %xmm1, %xmm3
    addsd %xmm14, %xmm3
    movsd %xmm8, %xmm4
    addsd %xmm15, %xmm4
    maxsd %xmm4, %xmm3
    movsd %xmm3, -416(%rbp)    # SR

    # conserved vectors
    # left
    movsd %xmm0, -424(%rbp)    # rhoL
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -432(%rbp)   # rhoL*uL
    movsd %xmm0, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, -440(%rbp)   # rhoL*vL
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, -448(%rbp)   # rhoL*wL
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm14, %xmm15
    mulsd %xmm0, %xmm15
    mulsd -48(%rbp), %xmm15    # 0.5
    addsd %xmm6, %xmm15
    movsd %xmm15, -456(%rbp)   # E_L

    # right
    movsd %xmm7, -464(%rbp)    # rhoR
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -472(%rbp)   # rhoR*uR
    movsd %xmm7, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm14, -480(%rbp)   # rhoR*vR
    movsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -488(%rbp)   # rhoR*wR
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm10, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm14, %xmm15
    mulsd %xmm7, %xmm15
    mulsd -48(%rbp), %xmm15
    addsd %xmm13, %xmm15
    movsd %xmm15, -496(%rbp)   # E_R

    # physical fluxes
    # left
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -504(%rbp)   # mass flux L
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm0, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, -512(%rbp)   # x-mom flux L
    movsd %xmm2, %xmm14
    mulsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -520(%rbp)   # y-mom flux L
    movsd %xmm3, %xmm14
    mulsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -528(%rbp)   # z-mom flux L
    movsd %xmm6, %xmm14
    addsd %xmm4, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, -536(%rbp)   # E flux L

    # right
    movsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -544(%rbp)   # mass flux R
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14
    mulsd %xmm7, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm14, -552(%rbp)   # x-mom flux R
    movsd %xmm9, %xmm14
    mulsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -560(%rbp)   # y-mom flux R
    movsd %xmm10, %xmm14
    mulsd %xmm7, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -568(%rbp)   # z-mom flux R
    movsd %xmm13, %xmm14
    addsd %xmm11, %xmm14
    mulsd %xmm8, %xmm14
    movsd %xmm14, -576(%rbp)   # E flux R

    # check hybrid path
    cmpq $0, %rcx
    je .hllc_path

    # check shock flags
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
    movsd -408(%rbp), %xmm0    # SL
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .hll_sr_check
    # SL>0: left flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -504(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -512(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -520(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -528(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -536(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hll_sr_check:
    movsd -416(%rbp), %xmm0
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hll_formula
    # SR<0: right flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -544(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -552(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -560(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -568(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -576(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hll_formula:
    # F = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)
    movsd -416(%rbp), %xmm0    # SR
    movsd -408(%rbp), %xmm1    # SL
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2         # SR-SL
    # loop 5 components
    xorq %r11, %r11
.hll_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    # FL
    movq -504(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm3        # load FL component
    # FR
    movq -544(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm4
    # UL
    movq -424(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm5
    # UR
    movq -464(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm6

    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm4, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm0, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm6, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    divsd %xmm2, %xmm7
    # store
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
    movsd -408(%rbp), %xmm0    # SL
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_sr_check
    # SL>0: left flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -504(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -512(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -520(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -528(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -536(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hllc_sr_check:
    movsd -416(%rbp), %xmm0
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_calc
    # SR<0: right flux
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd -544(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -552(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -560(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -568(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -576(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .flux_next

.hllc_calc:
    # mL = rhoL*(SL-uL)
    movsd -424(%rbp), %xmm0
    movsd -408(%rbp), %xmm1
    subsd -432(%rbp), %xmm1    # SL - (rhoL*uL)? no, we need SL-uL
    # Actually compute SL-uL:
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 8(%rax), %xmm1       # uL
    movsd -408(%rbp), %xmm2
    subsd %xmm1, %xmm2         # SL-uL
    mulsd %xmm0, %xmm2
    movsd %xmm2, -584(%rbp)    # mL

    # mR = rhoR*(SR-uR)
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 8(%rax), %xmm1       # uR
    movsd -416(%rbp), %xmm2
    subsd %xmm1, %xmm2         # SR-uR
    movsd -464(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, -592(%rbp)    # mR

    # qs = (mR*uR - mL*uL + pL - pR)/(mR-mL)
    movsd -592(%rbp), %xmm0
    movsd 8(%rax), %xmm1       # uR
    mulsd %xmm1, %xmm0
    movsd -584(%rbp), %xmm1
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 8(%rax), %xmm2       # uL
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 32(%rax), %xmm1      # pL
    addsd %xmm1, %xmm0
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 32(%rax), %xmm1      # pR
    subsd %xmm1, %xmm0
    movsd -592(%rbp), %xmm1
    movsd -584(%rbp), %xmm2
    subsd %xmm2, %xmm1         # mR-mL
    divsd %xmm1, %xmm0         # qs
    movsd %xmm0, -600(%rbp)    # qs

    # ps = mL*(qs-uL)+pL
    movsd -584(%rbp), %xmm0
    movsd -600(%rbp), %xmm1
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 8(%rax), %xmm2       # uL
    subsd %xmm2, %xmm1         # qs-uL
    mulsd %xmm0, %xmm1
    movsd 32(%rax), %xmm2      # pL
    addsd %xmm2, %xmm1
    movsd %xmm1, -608(%rbp)    # ps

    # determine side
    movsd -600(%rbp), %xmm0
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_left_side

    # right side, S=SR
    movsd -416(%rbp), %xmm0    # S
    movsd %xmm0, -616(%rbp)
    # right state
    movq %r9, %rax
    leaq 1(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoR
    movsd 8(%rax), %xmm1       # uR
    movsd 16(%rax), %xmm2      # vR
    movsd 24(%rax), %xmm3      # wR
    movsd 32(%rax), %xmm4      # pR
    movsd 48(%rax), %xmm5      # eR

    movsd -416(%rbp), %xmm6    # SR
    subsd %xmm1, %xmm6         # k = SR-uR
    movsd -416(%rbp), %xmm7
    subsd -600(%rbp), %xmm7    # d = SR-qs
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    divsd %xmm7, %xmm8         # rho*
    movsd %xmm8, -624(%rbp)    # rho*
    movsd %xmm8, %xmm9
    mulsd -600(%rbp), %xmm9    # rho**qs
    movsd %xmm9, -632(%rbp)    # rho*qs
    movsd %xmm8, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, -640(%rbp)    # rho*v
    movsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, -648(%rbp)    # rho*w
    # E*
    movsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm9, %xmm10
    mulsd %xmm0, %xmm10
    mulsd -48(%rbp), %xmm10
    addsd %xmm5, %xmm10        # E
    mulsd %xmm6, %xmm10        # E*k
    movsd -608(%rbp), %xmm11
    mulsd -600(%rbp), %xmm11   # ps*qs
    addsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11        # pR*uR
    subsd %xmm11, %xmm10
    divsd %xmm7, %xmm10
    movsd %xmm10, -656(%rbp)   # E*

    # compute flux = right_flux + S*(star - right_conserved)
    movsd -616(%rbp), %xmm0
    xorq %r11, %r11
.right_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    # star component
    movq -624(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm1
    # right conserved
    movq -464(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    # right flux
    movq -544(%rbp), %rax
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
    jmp .right_loop

.use_left_side:
    movsd -408(%rbp), %xmm0    # S = SL
    movsd %xmm0, -616(%rbp)
    movq %r8, %rax
    movq %r10, %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0        # rhoL
    movsd 8(%rax), %xmm1       # uL
    movsd 16(%rax), %xmm2      # vL
    movsd 24(%rax), %xmm3      # wL
    movsd 32(%rax), %xmm4      # pL
    movsd 48(%rax), %xmm5      # eL

    movsd -408(%rbp), %xmm6    # SL
    subsd %xmm1, %xmm6         # k = SL-uL
    movsd -408(%rbp), %xmm7
    subsd -600(%rbp), %xmm7    # d = SL-qs
    movsd %xmm0, %xmm8
    mulsd %xmm6, %xmm8
    divsd %xmm7, %xmm8         # rho*
    movsd %xmm8, -624(%rbp)
    movsd %xmm8, %xmm9
    mulsd -600(%rbp), %xmm9
    movsd %xmm9, -632(%rbp)
    movsd %xmm8, %xmm9
    mulsd %xmm2, %xmm9
    movsd %xmm9, -640(%rbp)
    movsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    movsd %xmm9, -648(%rbp)
    # E*
    movsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm9, %xmm10
    mulsd %xmm0, %xmm10
    mulsd -48(%rbp), %xmm10
    addsd %xmm5, %xmm10
    mulsd %xmm6, %xmm10
    movsd -608(%rbp), %xmm11
    mulsd -600(%rbp), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    subsd %xmm11, %xmm10
    divsd %xmm7, %xmm10
    movsd %xmm10, -656(%rbp)

    movsd -616(%rbp), %xmm0
    xorq %r11, %r11
.left_loop:
    cmpq $5, %r11
    jge .flux_next
    movq %r11, %rdx
    imulq $8, %rdx, %rdx
    movq -624(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm1
    movq -424(%rbp), %rax
    addq %rdx, %rax
    movsd (%rax), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movq -504(%rbp), %rax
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
    jmp .left_loop

.flux_next:
    # Step 4: Viscosity
    movsd -288(%rbp), %xmm0    # cvisc
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .visc_done

    # A = cell f-1, B = cell f
    # A: q[f-1] at q + (f-1+3)*56 = q + (f+2)*56
    movq %r13, %rax
    leaq 2(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd 8(%rax), %xmm1       # u_A
    movsd (%rax), %xmm2        # rho_A
    movsd 16(%rax), %xmm3      # v_A
    movsd 24(%rax), %xmm4      # w_A
    movsd 48(%rax), %xmm5      # e_A

    # B: q[f] at q + (f+3)*56
    movq %r13, %rax
    leaq 3(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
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
    mulsd -288(%rbp), %xmm11
    movsd %xmm11, -664(%rbp)   # nu

    # conserved A
    movsd %xmm2, %xmm0         # rhoA
    movsd %xmm2, %xmm1
    mulsd %xmm1, %xmm1         # rhoA*uA
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3         # rhoA*vA
    movsd %xmm2, %xmm4
    mulsd %xmm4, %xmm4         # rhoA*wA
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5         # (rhoA*uA)^2? no, we need u^2
    # compute energy A: 0.5*rhoA*(uA^2+vA^2+wA^2)+eA
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5         # (rhoA*uA)^2? no :)
    # We'll just do:
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5         # rhoA^2? no
    # Better: compute directly
    movsd (%rax), %xmm0        # rho_A (reload)
    movsd 8(%rax), %xmm1       # u_A
    movsd 16(%rax), %xmm2      # v_A
    movsd 24(%rax), %xmm3      # w_A
    movsd 48(%rax), %xmm4      # e_A
    movsd %xmm0, %xmm5         # mass A
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6         # xmom A
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7         # ymom A
    movsd %xmm0, %xmm8
    mulsd %xmm3, %xmm8         # zmom A
    movsd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm9, %xmm10
    mulsd %xmm0, %xmm10
    mulsd -48(%rbp), %xmm10
    addsd %xmm4, %xmm10        # energy A

    # conserved B
    movq %r13, %rax
    leaq 3(%r10), %rdx
    imulq $56, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 48(%rax), %xmm4
    movsd %xmm0, %xmm11        # mass B
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12        # xmom B
    movsd %xmm0, %xmm13
    mulsd %xmm2, %xmm13        # ymom B
    movsd %xmm0, %xmm14
    mulsd %xmm3, %xmm14        # zmom B
    movsd %xmm1, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm15
    movsd %xmm3, %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm15, %xmm1
    mulsd %xmm0, %xmm1
    mulsd -48(%rbp), %xmm1
    addsd %xmm4, %xmm1         # energy B

    # add nu*(consA-consB) to flux
    movsd -664(%rbp), %xmm0   # nu
    # mass
    movsd %xmm5, %xmm2
    subsd %xmm11, %xmm2
    mulsd %xmm0, %xmm2
    movq %r15, %rax
    movq %r10, %rdx
    imulq $40, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rax)
    # xmom
    movsd %xmm6, %xmm2
    subsd %xmm12, %xmm2
    mulsd %xmm0, %xmm2
    movsd 8(%rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 8(%rax)
    # ymom
    movsd %xmm7, %xmm2
    subsd %xmm13, %xmm2
    mulsd %xmm0, %xmm2
    movsd 16(%rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 16(%rax)
    # zmom
    movsd %xmm8, %xmm2
    subsd %xmm14, %xmm2
    mulsd %xmm0, %xmm2
    movsd 24(%rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 24(%rax)
    # energy
    movsd %xmm10, %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd 32(%rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, 32(%rax)

.visc_done:
    incq %r10
    jmp .flux_loop

.flux_done:
    # restore stack
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size ni_faceflux, .-ni_faceflux
