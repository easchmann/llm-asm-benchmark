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
    subq  $256, %rsp

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # r8  = tiny
    # r9  = smalldens
    # 16(%rbp) = smallpres
    # 24(%rbp) = cvisc
    # 32(%rbp) = flux
    
    movq %rdi, %r15          # n
    movq %rsi, %rbx          # q
    movq %rdx, %r12          # shock
    movq %rcx, %r13          # hybrid
    movsd %xmm0, %xmm8       # tiny (first XMM arg is in xmm0)
    movsd %xmm1, %xmm9       # smalldens
    movsd 16(%rbp), %xmm10   # smallpres
    movsd 24(%rbp), %xmm11   # cvisc
    movq 32(%rbp), %r14      # flux
    
    # Save constants to memory slots
    movsd %xmm8, -8(%rbp)    # tiny
    movsd %xmm9, -16(%rbp)   # smalldens
    movsd %xmm10, -24(%rbp)  # smallpres
    movsd %xmm11, -32(%rbp)  # cvisc
    
    # Allocate coefficient array: (n+2) doubles
    leaq 8(,%r15,8), %rax    # (n+2)*8
    subq %rax, %rsp
    movq %rsp, %r9           # coef array
    
    # Allocate left/right reconstructed states
    # Each state has 7 doubles per cell, n+2 cells, 2 states
    leaq (,%r15,8), %rax
    addq $16, %rax           # (n+2)*8
    imulq $14, %rax          # 14*(n+2)*8 for both left and right
    subq %rax, %rsp
    movq %rsp, %r10          # left array base
    movq %r10, %r11          # left array
    leaq (,%r15,8), %rax
    addq $16, %rax
    imulq $7, %rax
    addq %rax, %r11          # right array base
    
    # ============ STEP 1: Flattening coefficients ============
    movq $-1, %rdi           # c = -1
    
.Lflatten_loop:
    # Load pressures for cells c-2,c-1,c,c+1,c+2
    # Cell index = i, array offset = 7*(i+3)*8 + 4*8
    # p(c-2): i=c-2
    leaq -2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm0     # p(c-2)
    
    # p(c-1): i=c-1
    leaq -1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm1     # p(c-1)
    
    # p(c): i=c
    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm2     # p(c)
    
    # p(c+1): i=c+1
    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm3     # p(c+1)
    
    # p(c+2): i=c+2
    leaq 2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 32(%r8), %xmm4     # p(c+2)
    
    # d = |p(c+1)-p(c-1)|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd .Labsmask(%rip), %xmm5
    
    # denom = max(|p(c+2)-p(c-2)|, 1e-99)
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd .Labsmask(%rip), %xmm6
    maxsd .Lsmall(%rip), %xmm6
    
    # b = d/denom
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    
    # z = d/(gamma*p(c))
    movsd 40(%r8), %xmm6     # gamma of cell c (r8 currently points to c+2, so need to recompute)
    # Actually r8 was modified; recompute cell c gamma
    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 40(%r8), %xmm6     # gamma(c)
    movsd 32(%r8), %xmm0     # p(c)
    mulsd %xmm6, %xmm0
    movsd %xmm5, %xmm6
    divsd %xmm0, %xmm6       # z = d/(gamma*p(c))
    
    # Check u(c+1) < u(c)
    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 8(%r8), %xmm0      # u(c+1)
    
    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd 8(%r8), %xmm1      # u(c)
    
    xorl %eax, %eax
    ucomisd %xmm1, %xmm0
    setb %al
    testl %eax, %eax
    jz .Lflatten_one
    
    # Compute coefficient
    movsd .Lc85(%rip), %xmm0
    subsd %xmm7, %xmm0
    divsd .Lc10(%rip), %xmm0
    
    movsd .Lc75(%rip), %xmm1
    subsd %xmm6, %xmm1
    divsd .Lc50(%rip), %xmm1
    
    maxsd %xmm1, %xmm0
    maxsd .Lzerod(%rip), %xmm0
    minsd .Lone(%rip), %xmm0
    jmp .Lflatten_store
    
.Lflatten_one:
    movsd .Lone(%rip), %xmm0
    
.Lflatten_store:
    leaq 1(%rdi), %rax
    movsd %xmm0, (%r9,%rax,8)
    
    incq %rdi
    cmpq %r15, %rdi
    jle .Lflatten_loop
    
    # ============ STEP 2: Reconstruction ============
    movq $-1, %rdi           # c = -1
    
.Lrecon_cell_loop:
    xorl %esi, %esi          # variable index 0..6
    
.Lrecon_var_loop:
    # Load s0..s4 for cell c, variable v
    # s0 = cell c-2, s1 = c-1, s2 = c, s3 = c+1, s4 = c+2
    leaq -2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm0  # s0
    
    leaq -1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm1  # s1
    
    movq %rdi, %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm2  # s2
    
    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm3  # s3
    
    leaq 2(%rdi), %rax
    imulq $7, %rax
    addq $21, %rax
    movq %rbx, %r8
    leaq (%r8,%rax,8), %r8
    movsd (%r8,%rsi,8), %xmm4  # s4
    
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc14(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm12      # b1
    
    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13(%rip), %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc14(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm13      # b2
    
    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc13(%rip), %xmm5
    
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc14(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, %xmm14      # b3
    
    # tau = |b1-b3|
    movsd %xmm12, %xmm0
    subsd %xmm14, %xmm0
    andpd .Labsmask(%rip), %xmm0
    movsd %xmm0, %xmm15      # tau
    
    # c1 = 1 + tau/(b1+1e-36)
    movsd .Leps(%rip), %xmm0
    addsd %xmm12, %xmm0
    movsd %xmm15, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, %xmm4       # c1
    
    # c2 = 1 + tau/(b2+1e-36)
    movsd .Leps(%rip), %xmm0
    addsd %xmm13, %xmm0
    movsd %xmm15, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, %xmm5       # c2
    
    # c3 = 1 + tau/(b3+1e-36)
    movsd .Leps(%rip), %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm15, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, %xmm6       # c3
    
    # Right weights: 0.1*c1, 0.6*c2, 0.3*c3, normalized
    movsd .Lc1(%rip), %xmm7
    mulsd %xmm4, %xmm7       # 0.1*c1
    movsd .Lc6(%rip), %xmm8
    mulsd %xmm5, %xmm8       # 0.6*c2
    movsd .Lc3(%rip), %xmm9
    mulsd %xmm6, %xmm9       # 0.3*c3
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10      # sum
    divsd %xmm10, %xmm7
    divsd %xmm10, %xmm8
    divsd %xmm10, %xmm9
    
    # right = (2s0-7s1+11s2)/6 * w1 + (-s1+5s2+2s3)/6 * w2 + (2s2+5s3-s4)/6 * w3
    # term1
    movsd %xmm0, %xmm10
    addsd %xmm10, %xmm10      # 2*s0
    movsd %xmm1, %xmm11
    mulsd .L7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm2, %xmm11
    mulsd .L11(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .L6(%rip), %xmm10
    mulsd %xmm7, %xmm10       # * w1
    movsd %xmm10, %xmm12      # right accumulator
    
    # term2
    movsd %xmm1, %xmm10
    xorps %xmm11, %xmm11
    subsd %xmm10, %xmm11      # -s1
    movsd %xmm2, %xmm10
    mulsd .L5(%rip), %xmm10
    addsd %xmm10, %xmm11
    movsd %xmm3, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm11      # +2s3
    divsd .L6(%rip), %xmm11
    mulsd %xmm8, %xmm11       # * w2
    addsd %xmm11, %xmm12
    
    # term3
    movsd %xmm2, %xmm10
    addsd %xmm10, %xmm10      # 2*s2
    movsd %xmm3, %xmm11
    mulsd .L5(%rip), %xmm11
    addsd %xmm11, %xmm10
    subsd %xmm4, %xmm10       # -s4
    divsd .L6(%rip), %xmm10
    mulsd %xmm9, %xmm10       # * w3
    addsd %xmm10, %xmm12      # right value
    
    # Left weights: 0.3*c1, 0.6*c2, 0.1*c3, normalized
    movsd .Lc3(%rip), %xmm7
    mulsd %xmm4, %xmm7
    movsd .Lc6(%rip), %xmm8
    mulsd %xmm5, %xmm8
    movsd .Lc1(%rip), %xmm9
    mulsd %xmm6, %xmm9
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10
    addsd %xmm9, %xmm10
    divsd %xmm10, %xmm7
    divsd %xmm10, %xmm8
    divsd %xmm10, %xmm9
    
    # left = (-s0+5s1+2s2)/6 * w1 + (2s1+5s2-s3)/6 * w2 + (11s2-7s3+2s4)/6 * w3
    # term1
    movsd %xmm0, %xmm10
    xorps %xmm11, %xmm11
    subsd %xmm10, %xmm11      # -s0
    movsd %xmm1, %xmm10
    mulsd .L5(%rip), %xmm10
    addsd %xmm10, %xmm11
    movsd %xmm2, %xmm10
    addsd %xmm10, %xmm10
    addsd %xmm10, %xmm11      # +2s2
    divsd .L6(%rip), %xmm11
    mulsd %xmm7, %xmm11       # * w1
    movsd %xmm11, %xmm13      # left accumulator
    
    # term2
    movsd %xmm1, %xmm10
    addsd %xmm10, %xmm10      # 2*s1
    movsd %xmm2, %xmm11
    mulsd .L5(%rip), %xmm11
    addsd %xmm11, %xmm10
    subsd %xmm3, %xmm10       # -s3
    divsd .L6(%rip), %xmm10
    mulsd %xmm8, %xmm10       # * w2
    addsd %xmm10, %xmm13
    
    # term3
    movsd %xmm2, %xmm10
    mulsd .L11(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd .L7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10      # +2s4
    divsd .L6(%rip), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm13      # left value
    
    # Mix with cell value: coef * value + (1-coef)*s2
    leaq 1(%rdi), %rax
    movsd (%r9,%rax,8), %xmm14   # coef
    
    # right = coef*right + (1-coef)*s2
    movsd %xmm14, %xmm10
    mulsd %xmm12, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, %xmm12
    
    # left = coef*left + (1-coef)*s2
    movsd %xmm14, %xmm10
    mulsd %xmm13, %xmm10
    movsd .Lone(%rip), %xmm11
    subsd %xmm14, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, %xmm13
    
    # Check (right-s2)*(s2-left) <= 0 => set both to s2
    movsd %xmm12, %xmm10
    subsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
    subsd %xmm13, %xmm11
    mulsd %xmm11, %xmm10
    ucomisd .Lzerod(%rip), %xmm10
    jbe .Lreset_to_s2
    jmp .Lafter_reset
    
.Lreset_to_s2:
    movsd %xmm2, %xmm12
    movsd %xmm2, %xmm13
    
.Lafter_reset:
    # Apply floor
    cmpl $0, %esi
    jne .Lnot_density
    movsd -16(%rbp), %xmm0
    maxsd %xmm0, %xmm12
    maxsd %xmm0, %xmm13
    jmp .Lstore_states
.Lnot_density:
    cmpl $4, %esi
    jne .Lstore_states
    movsd -24(%rbp), %xmm0
    maxsd %xmm0, %xmm12
    maxsd %xmm0, %xmm13
    
.Lstore_states:
    # Store left state
    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq %rsi, %rax
    movsd %xmm13, (%r10,%rax,8)
    
    # Store right state
    leaq 1(%rdi), %rax
    imulq $7, %rax
    addq %rsi, %rax
    movsd %xmm12, (%r11,%rax,8)
    
    incq %rsi
    cmpq $7, %rsi
    jl .Lrecon_var_loop
    
    incq %rdi
    cmpq %r15, %rdi
    jle .Lrecon_cell_loop
    
    # ============ STEP 3: Riemann solver ============
    xorl %edi, %edi          # f
    
.Lface_loop:
    # Left state = right of cell f-1, stored at index f in right array
    # Right state = left of cell f, stored at index f+1 in left array
    
    movq %rdi, %rax
    imulq $7, %rax
    leaq (%r11,%rax,8), %r8    # right array base +f*7
    
    leaq 1(%rdi), %rax
    imulq $7, %rax
    leaq (%r10,%rax,8), %r9    # left array base +(f+1)*7
    
    # Load left state
    movsd (%r8), %xmm0         # rhoL
    movsd 8(%r8), %xmm1        # uL
    movsd 16(%r8), %xmm2       # vL
    movsd 24(%r8), %xmm3       # wL
    movsd 32(%r8), %xmm4       # pL
    movsd 40(%r8), %xmm5       # gammaL
    movsd 48(%r8), %xmm6       # eL (internal energy per volume)
    
    # Load right state
    movsd (%r9), %xmm7         # rhoR
    movsd 8(%r9), %xmm8        # uR
    movsd 16(%r9), %xmm9       # vR
    movsd 24(%r9), %xmm10      # wR
    movsd 32(%r9), %xmm11      # pR
    movsd 40(%r9), %xmm12      # gammaR
    movsd 48(%r9), %xmm13      # eR
    
    # Save to stack for later use
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    movsd %xmm4, -72(%rbp)
    movsd %xmm5, -80(%rbp)
    movsd %xmm6, -88(%rbp)
    movsd %xmm7, -96(%rbp)
    movsd %xmm8, -104(%rbp)
    movsd %xmm9, -112(%rbp)
    movsd %xmm10, -120(%rbp)
    movsd %xmm11, -128(%rbp)
    movsd %xmm12, -136(%rbp)
    movsd %xmm13, -144(%rbp)
    
    # Check min density/pressure
    movsd -40(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd -8(%rbp), %xmm1      # tiny
    ucomisd %xmm1, %xmm0
    jb .Lzero_flux
    
    # Compute sound speeds
    movsd -40(%rbp), %xmm0     # rhoL
    movsd -80(%rbp), %xmm1     # gammaL
    mulsd -72(%rbp), %xmm1     # gammaL*pL
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm14       # aL
    
    movsd -96(%rbp), %xmm0     # rhoR
    movsd -136(%rbp), %xmm1    # gammaR
    mulsd -128(%rbp), %xmm1    # gammaR*pR
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm15       # aR
    
    # SL = min(uL-aL, uR-aR)
    movsd -48(%rbp), %xmm0     # uL
    subsd %xmm14, %xmm0        # uL-aL
    movsd -104(%rbp), %xmm1    # uR
    subsd %xmm15, %xmm1        # uR-aR
    minsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)    # SL
    
    # SR = max(uL+aL, uR+aR)
    movsd -48(%rbp), %xmm0
    addsd %xmm14, %xmm0
    movsd -104(%rbp), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp)    # SR
    
    # Compute conserved vectors
    # Left conserved
    movsd -40(%rbp), %xmm0     # rhoL
    movsd -48(%rbp), %xmm1     # uL
    mulsd %xmm1, %xmm0         # rhoL*uL
    movsd -56(%rbp), %xmm2     # vL
    movsd -64(%rbp), %xmm3     # wL
    movsd -40(%rbp), %xmm4     # rhoL
    mulsd %xmm4, %xmm2         # rhoL*vL
    movsd -40(%rbp), %xmm4
    mulsd %xmm4, %xmm3         # rhoL*wL
    
    # Left energy: 0.5*rhoL*(uL^2+vL^2+wL^2)+eL
    movsd -48(%rbp), %xmm4
    mulsd %xmm4, %xmm4         # uL^2
    movsd -56(%rbp), %xmm5
    mulsd %xmm5, %xmm5         # vL^2
    addsd %xmm5, %xmm4
    movsd -64(%rbp), %xmm5
    mulsd %xmm5, %xmm5         # wL^2
    addsd %xmm5, %xmm4
    mulsd .Lhalf(%rip), %xmm4
    mulsd -40(%rbp), %xmm4     # *rhoL
    addsd -88(%rbp), %xmm4     # +eL
    
    movsd %xmm0, -168(%rbp)    # rhoL*uL
    movsd %xmm2, -176(%rbp)    # rhoL*vL
    movsd %xmm3, -184(%rbp)    # rhoL*wL
    movsd %xmm4, -192(%rbp)    # EL
    
    # Right conserved
    movsd -96(%rbp), %xmm0     # rhoR
    movsd -104(%rbp), %xmm1    # uR
    mulsd %xmm1, %xmm0         # rhoR*uR
    movsd -112(%rbp), %xmm2    # vR
    movsd -120(%rbp), %xmm3    # wR
    movsd -96(%rbp), %xmm4
    mulsd %xmm4, %xmm2
    movsd -96(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    
    movsd -104(%rbp), %xmm4
    mulsd %xmm4, %xmm4
    movsd -112(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd -120(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd .Lhalf(%rip), %xmm4
    mulsd -96(%rbp), %xmm4
    addsd -144(%rbp), %xmm4
    
    movsd %xmm0, -200(%rbp)    # rhoR*uR
    movsd %xmm2, -208(%rbp)    # rhoR*vR
    movsd %xmm3, -216(%rbp)    # rhoR*wR
    movsd %xmm4, -224(%rbp)    # ER
    
    # Physical fluxes
    # Left flux: Fx_L = (rhoL*uL, rhoL*uL^2+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL)
    movsd -168(%rbp), %xmm0    # rhoL*uL
    movsd -48(%rbp), %xmm1
    mulsd -168(%rbp), %xmm1    # rhoL*uL^2
    addsd -72(%rbp), %xmm1     # +pL
    movsd -48(%rbp), %xmm2
    mulsd -176(%rbp), %xmm2    # rhoL*uL*vL
    movsd -48(%rbp), %xmm3
    mulsd -184(%rbp), %xmm3    # rhoL*uL*wL
    movsd -192(%rbp), %xmm4
    addsd -72(%rbp), %xmm4     # EL+pL
    mulsd -48(%rbp), %xmm4     # *(EL+pL)*uL
    
    movsd %xmm0, -232(%rbp)
    movsd %xmm1, -240(%rbp)
    movsd %xmm2, -248(%rbp)
    movsd %xmm3, -256(%rbp)
    movsd %xmm4, -264(%rbp)
    
    # Right flux
    movsd -200(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    mulsd -200(%rbp), %xmm1
    addsd -128(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd -208(%rbp), %xmm2
    movsd -104(%rbp), %xmm3
    mulsd -216(%rbp), %xmm3
    movsd -224(%rbp), %xmm4
    addsd -128(%rbp), %xmm4
    mulsd -104(%rbp), %xmm4
    
    movsd %xmm0, -272(%rbp)
    movsd %xmm1, -280(%rbp)
    movsd %xmm2, -288(%rbp)
    movsd %xmm3, -296(%rbp)
    movsd %xmm4, -304(%rbp)
    
    # Check hybrid/shock
    cmpq $0, %r13
    je .Lnot_hybrid
    
    # Hybrid mode: check shock flags
    # shock[f-1+1] = shock[f], shock[f+1] = shock[f+1]
    movq %rdi, %rax
    movq (%r12,%rax,8), %rax
    testq %rax, %rax
    jnz .Lhybrid_active
    leaq 1(%rdi), %rax
    movq (%r12,%rax,8), %rax
    testq %rax, %rax
    jnz .Lhybrid_active
    jmp .Lnot_hybrid
    
.Lhybrid_active:
    movsd -152(%rbp), %xmm0    # SL
    ucomisd .Lzerod(%rip), %xmm0
    ja .Luse_left_flux
    movsd -160(%rbp), %xmm0    # SR
    ucomisd .Lzerod(%rip), %xmm0
    jb .Luse_right_flux
    
    # HLL flux
    movsd -160(%rbp), %xmm0    # SR
    mulsd -232(%rbp), %xmm0    # SR*FL
    movsd -152(%rbp), %xmm1    # SL
    mulsd -272(%rbp), %xmm1    # SL*FR
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1    # SR*SL
    movsd -168(%rbp), %xmm2    # rhoL*uL
    movsd -200(%rbp), %xmm3
    subsd %xmm3, %xmm2         # rhoL*uL - rhoR*uR
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)    # flux[0]
    
    movsd -160(%rbp), %xmm0
    mulsd -240(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -280(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -192(%rbp), %xmm2    # EL
    subsd -224(%rbp), %xmm2    # EL-ER
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -320(%rbp)    # flux[1]
    
    movsd -160(%rbp), %xmm0
    mulsd -248(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -288(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -176(%rbp), %xmm2
    subsd -208(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -328(%rbp)    # flux[2]
    
    movsd -160(%rbp), %xmm0
    mulsd -256(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -296(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -184(%rbp), %xmm2
    subsd -216(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)    # flux[3]
    
    movsd -160(%rbp), %xmm0
    mulsd -264(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    mulsd -304(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd -160(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    movsd -264(%rbp), %xmm2
    subsd -304(%rbp), %xmm2
    # Actually need conserved difference, not flux
    # Use EL-ER for energy
    movsd -192(%rbp), %xmm2
    subsd -224(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd -160(%rbp), %xmm1
    subsd -152(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)    # flux[4]
    jmp .Lstore_flux
    
.Lnot_hybrid:
    # Non-hybrid mode
    movsd -152(%rbp), %xmm0    # SL
    ucomisd .Lzerod(%rip), %xmm0
    jae .Luse_left_flux
    movsd -160(%rbp), %xmm0    # SR
    ucomisd .Lzerod(%rip), %xmm0
    jb .Luse_right_flux
    
    # Need mL, mR
    movsd -40(%rbp), %xmm0     # rhoL
    movsd -152(%rbp), %xmm1    # SL
    subsd -48(%rbp), %xmm1     # SL-uL
    mulsd %xmm1, %xmm0         # mL
    movsd %xmm0, -352(%rbp)
    
    movsd -96(%rbp), %xmm0     # rhoR
    movsd -160(%rbp), %xmm1    # SR
    subsd -104(%rbp), %xmm1    # SR-uR
    mulsd %xmm1, %xmm0         # mR
    movsd %xmm0, -360(%rbp)
    
    # qs = (mR*uR - mL*uL + pL - pR)/(mR-mL)
    movsd -360(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0    # mR*uR
    movsd -352(%rbp), %xmm1
    mulsd -48(%rbp), %xmm1     # mL*uL
    subsd %xmm1, %xmm0
    addsd -72(%rbp), %xmm0     # +pL
    subsd -128(%rbp), %xmm0     # -pR
    movsd -360(%rbp), %xmm1
    subsd -352(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)    # qs
    
    # ps = mL*(qs-uL)+pL
    movsd -368(%rbp), %xmm0
    subsd -48(%rbp), %xmm0
    mulsd -352(%rbp), %xmm0
    addsd -72(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)    # ps
    
    # Determine side
    movsd -368(%rbp), %xmm0
    ucomisd .Lzerod(%rip), %xmm0
    jae .Luse_left_side
    jmp .Luse_right_side
    
.Luse_left_flux:
    # Use left flux
    movsd -232(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    movsd -264(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    jmp .Lstore_flux
    
.Luse_right_flux:
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    jmp .Lstore_flux
    
.Luse_left_side:
    # Left side, S=SL
    movsd -152(%rbp), %xmm0    # S
    movsd %xmm0, -384(%rbp)
    jmp .Lcompute_star
    
.Luse_right_side:
    movsd -160(%rbp), %xmm0    # S
    movsd %xmm0, -384(%rbp)
    jmp .Lcompute_star
    
.Lcompute_star:
    # S = S, side defined by S=SL or SR
    movsd -384(%rbp), %xmm0    # S
    # For left side
    movsd %xmm0, %xmm5         # S
    # k = S - uL
    movsd -48(%rbp), %xmm1
    movsd %xmm5, %xmm2
    subsd %xmm1, %xmm2         # kL
    
    # d = S - qs
    movsd -368(%rbp), %xmm1
    movsd %xmm5, %xmm3
    subsd %xmm1, %xmm3         # d
    
    # rho_star = rhoL*k/d
    movsd -40(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    divsd %xmm3, %xmm4         # rho*
    
    # flux = F_L + S*(U* - U_L)
    movsd -232(%rbp), %xmm0    # FL0
    movsd %xmm4, %xmm1
    subsd -40(%rbp), %xmm1     # rho* - rhoL
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)
    
    # momentum x
    movsd %xmm4, %xmm0
    mulsd -368(%rbp), %xmm0    # rho* * qs
    movsd -240(%rbp), %xmm1    # FL1
    movsd %xmm0, %xmm2
    subsd -168(%rbp), %xmm2    # rho*qs - rhoL*uL
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -320(%rbp)
    
    # momentum y
    movsd %xmm4, %xmm0
    mulsd -56(%rbp), %xmm0     # rho* * vL
    movsd -248(%rbp), %xmm1    # FL2
    movsd %xmm0, %xmm2
    subsd -176(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -328(%rbp)
    
    # momentum z
    movsd %xmm4, %xmm0
    mulsd -64(%rbp), %xmm0     # rho* * wL
    movsd -256(%rbp), %xmm1    # FL3
    movsd %xmm0, %xmm2
    subsd -184(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -336(%rbp)
    
    # energy
    movsd -192(%rbp), %xmm0    # EL
    movsd -72(%rbp), %xmm1     # pL
    mulsd -48(%rbp), %xmm1     # pL*uL
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2         # EL - pL*uL
    addsd -376(%rbp), %xmm2    # + ps*qs
    mulsd %xmm4, %xmm2         # *rho*??? wait formula says energy*k + ps*qs - p*u
    # Actually star energy = (energy*k + ps*qs - p*u)/d
    # k = S-uL
    movsd -192(%rbp), %xmm0
    mulsd %xmm2, %xmm0         # EL*k (k=xmm2)
    movsd -376(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1    # ps*qs
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd -48(%rbp), %xmm1     # pL*uL
    subsd %xmm1, %xmm0
    divsd %xmm3, %xmm0         # /d
    # flux energy = FL4 + S*(E*-EL)
    movsd -264(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd -192(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -344(%rbp)
    jmp .Lstore_flux
    
.Lzero_flux:
    xorps %xmm0, %xmm0
    movsd %xmm0, -312(%rbp)
    movsd %xmm0, -320(%rbp)
    movsd %xmm0, -328(%rbp)
    movsd %xmm0, -336(%rbp)
    movsd %xmm0, -344(%rbp)
    
.Lstore_flux:
    # Store flux to output
    movq %rdi, %rax
    imulq $5, %rax
    leaq (%r14,%rax,8), %r8
    
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 32(%r8)
    
    # ============ STEP 4: Viscosity ============
    movsd -32(%rbp), %xmm0    # cvisc
    ucomisd .Lzerod(%rip), %xmm0
    je .Lno_viscosity
    
    # nu = cvisc * max(uA-uB, 0)
    # uA = uL from above (left cell f-1)
    movsd -48(%rbp), %xmm0    # uL
    subsd -104(%rbp), %xmm0   # uL-uR
    maxsd .Lzerod(%rip), %xmm0
    mulsd -32(%rbp), %xmm0    # *cvisc
    movsd %xmm0, -392(%rbp)   # nu
    
    # Compute conserved A - conserved B
    # A = left cell, B = right cell
    movsd -40(%rbp), %xmm0    # rhoL
    subsd -96(%rbp), %xmm0    # rhoL-rhoR
    movsd -168(%rbp), %xmm1   # rhoL*uL
    subsd -200(%rbp), %xmm1
    movsd -176(%rbp), %xmm2   # rhoL*vL
    subsd -208(%rbp), %xmm2
    movsd -184(%rbp), %xmm3   # rhoL*wL
    subsd -216(%rbp), %xmm3
    movsd -192(%rbp), %xmm4   # EL
    subsd -224(%rbp), %xmm4   # EL-ER
    
    # Add nu*(A-B) to flux
    movsd -392(%rbp), %xmm5
    mulsd %xmm5, %xmm0
    movsd -312(%rbp), %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, -312(%rbp)
    
    mulsd %xmm5, %xmm1
    movsd -320(%rbp), %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, -320(%rbp)
    
    mulsd %xmm5, %xmm2
    movsd -328(%rbp), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, -328(%rbp)
    
    mulsd %xmm5, %xmm3
    movsd -336(%rbp), %xmm6
    addsd %xmm3, %xmm6
    movsd %xmm6, -336(%rbp)
    
    mulsd %xmm5, %xmm4
    movsd -344(%rbp), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -344(%rbp)
    
    # Store updated flux
    movq %rdi, %rax
    imulq $5, %rax
    leaq (%r14,%rax,8), %r8
    movsd -312(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd -320(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd -328(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd -336(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd -344(%rbp), %xmm0
    movsd %xmm0, 32(%r8)
    
.Lno_viscosity:
    incq %rdi
    cmpq %r15, %rdi
    jle .Lface_loop
    
    # Restore stack and return
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Labsmask:  .quad 0x7fffffffffffffff
.Lone:      .double 1.0
.Lzerod:    .double 0.0
.Lhalf:     .double 0.5
.Leps:      .double 1.0e-36
.Lsmall:    .double 1.0e-99
.Lc85:      .double 0.85
.Lc10:      .double 0.10
.Lc75:      .double 0.75
.Lc50:      .double 0.50
.Lc13:      .double 13.0/12.0
.Lc14:      .double 0.25
.Lc1:       .double 0.1
.Lc3:       .double 0.3
.Lc6:       .double 0.6
.L5:        .double 5.0
.L6:        .double 6.0
.L7:        .double 7.0
.L11:       .double 11.0
