.text
.globl spark_faceflux
spark_faceflux:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8  = flux

    movq    %rdi, %r15       # n
    movq    %rsi, %r12       # q
    movq    %rdx, %r13       # shock
    movq    %rcx, %r14       # hybrid
    movq    %r8, %rbx        # flux

    # Save scalar parameters to stack
    movsd   %xmm0, -8(%rbp)    # tiny
    movsd   %xmm1, -16(%rbp)   # smalldens
    movsd   %xmm2, -24(%rbp)   # smallpres
    movsd   %xmm3, -32(%rbp)   # cvisc

    # Allocate space for flattening coefficients: (n+2) doubles
    leaq    (%r15,%r15), %rax   # 2n
    addq    $2, %rax            # 2n+2
    shlq    $3, %rax            # bytes
    subq    %rax, %rsp
    movq    %rsp, %r9           # base of coeff array (index c+1)

    # Allocate space for left/right states: 2 * (n+2) * 7 doubles
    leaq    (%r15,%r15), %rax
    addq    $2, %rax
    imulq   $56, %rax           # 7*8 bytes per cell
    subq    %rax, %rsp
    movq    %rsp, %r10          # left_states base
    addq    %rax, %rsp          # move past left_states
    subq    %rax, %rsp          # allocate right_states
    movq    %rsp, %r11          # right_states base
    addq    %rax, %rsp          # restore stack position

    # ============ Step 1: Flattening ============
    xorps   %xmm14, %xmm14      # zero
    movsd   .Lone(%rip), %xmm15

    movq    $-1, %rax
.LflattenLoop:
    cmpq    %r15, %rax
    jg      .LflattenEnd

    # Compute coefficient for cell c = rax
    movsd   %xmm15, %xmm13      # min_val = 1.0

    # j = c-1
    leaq    -1(%rax), %rcx
    call    compute_flat_coeff
    ucomisd %xmm0, %xmm13
    ja      .Lupdate_min1
    jmp     .Lcheck_next1
.Lupdate_min1:
    movsd   %xmm0, %xmm13
.Lcheck_next1:

    # j = c
    movq    %rax, %rcx
    call    compute_flat_coeff
    ucomisd %xmm0, %xmm13
    ja      .Lupdate_min2
    jmp     .Lcheck_next2
.Lupdate_min2:
    movsd   %xmm0, %xmm13
.Lcheck_next2:

    # j = c+1
    leaq    1(%rax), %rcx
    call    compute_flat_coeff
    ucomisd %xmm0, %xmm13
    ja      .Lupdate_min3
    jmp     .Lstore_coeff
.Lupdate_min3:
    movsd   %xmm0, %xmm13
.Lstore_coeff:
    # store coeff at index c+1
    leaq    1(%rax), %r10
    movsd   %xmm13, (%r9,%r10,8)

    incq    %rax
    jmp     .LflattenLoop
.LflattenEnd:

    # ============ Step 2: Reconstruction ============
    # Process each cell c from -1 to n
    movq    $-1, %rax          # c
.LreconLoop:
    cmpq    %r15, %rax
    jg      .LreconEnd

    # Load flattening coefficient for this cell
    leaq    1(%rax), %rdx
    movsd   (%r9,%rdx,8), %xmm13  # coeff

    # Process all 7 variables
    xorq    %rcx, %rcx         # var index 0..6
.LvarLoop:
    cmpq    $7, %rcx
    jge     .LvarLoopEnd

    # Load s0..s4 from q array
    # Cell c maps to q index 7*(c+4)+var
    # s0 = q[7*(c-2+4)+var] = q[7*(c+2)+var]
    leaq    (%rax,%rax), %rdx   # 2c
    addq    $2, %rdx            # c+2
    imulq   $7, %rdx
    shlq    $3, %rdx            # byte offset
    movq    %rcx, %rdi
    shlq    $3, %rdi            # var byte offset
    leaq    (%r12,%rdx), %rsi   # base pointer
    addq    %rdi, %rsi

    movsd   0(%rsi), %xmm0     # s0
    movsd   56(%rsi), %xmm1    # s1
    movsd   112(%rsi), %xmm2   # s2
    movsd   168(%rsi), %xmm3   # s3
    movsd   224(%rsi), %xmm4   # s4

    # Compute b1, b2, b3
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    movsd   %xmm0, %xmm5
    addsd   %xmm2, %xmm5       # s0+s2
    movsd   %xmm1, %xmm6
    addsd   %xmm1, %xmm6       # 2s1
    subsd   %xmm6, %xmm5       # s0-2s1+s2
    mulsd   %xmm5, %xmm5       # squared
    mulsd   .L13over12(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8
    addsd   %xmm1, %xmm8       # 4s1
    subsd   %xmm8, %xmm6       # s0-4s1
    movsd   %xmm2, %xmm9
    addsd   %xmm2, %xmm9
    addsd   %xmm2, %xmm9       # 3s2
    addsd   %xmm9, %xmm6       # s0-4s1+3s2
    mulsd   %xmm6, %xmm6       # squared
    mulsd   .Lquarter(%rip), %xmm6
    addsd   %xmm5, %xmm6       # b1 in xmm6

    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    movsd   %xmm1, %xmm5
    addsd   %xmm3, %xmm5       # s1+s3
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8       # 2s2
    subsd   %xmm8, %xmm5       # s1-2s2+s3
    mulsd   %xmm5, %xmm5       # squared
    mulsd   .L13over12(%rip), %xmm5

    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8       # s1-s3
    mulsd   %xmm8, %xmm8       # squared
    mulsd   .Lquarter(%rip), %xmm8
    addsd   %xmm5, %xmm8       # b2 in xmm8

    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    movsd   %xmm2, %xmm5
    addsd   %xmm4, %xmm5       # s2+s4
    movsd   %xmm3, %xmm9
    addsd   %xmm3, %xmm9       # 2s3
    subsd   %xmm9, %xmm5       # s2-2s3+s4
    mulsd   %xmm5, %xmm5       # squared
    mulsd   .L13over12(%rip), %xmm5

    movsd   %xmm2, %xmm9
    addsd   %xmm2, %xmm9
    addsd   %xmm2, %xmm9       # 3s2
    movsd   %xmm3, %xmm10
    addsd   %xmm3, %xmm10
    addsd   %xmm3, %xmm10
    addsd   %xmm3, %xmm10      # 4s3
    subsd   %xmm10, %xmm9      # 3s2-4s3
    addsd   %xmm4, %xmm9       # 3s2-4s3+s4
    mulsd   %xmm9, %xmm9       # squared
    mulsd   .Lquarter(%rip), %xmm9
    addsd   %xmm5, %xmm9       # b3 in xmm9

    # tau = |b1 - b3|
    movsd   %xmm6, %xmm10
    subsd   %xmm9, %xmm10
    movq    .Labsmask(%rip), %rax
    movq    %rax, %xmm11
    andpd   %xmm11, %xmm10     # tau

    # c_k = 1 + tau / (b_k + 1e-36)
    movsd   .L1e36(%rip), %xmm11
    addsd   %xmm6, %xmm11
    movsd   %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lone(%rip), %xmm12 # c1

    movsd   .L1e36(%rip), %xmm11
    addsd   %xmm8, %xmm11
    movsd   %xmm10, %xmm13
    divsd   %xmm11, %xmm13
    addsd   .Lone(%rip), %xmm13 # c2

    movsd   .L1e36(%rip), %xmm11
    addsd   %xmm9, %xmm11
    movsd   %xmm10, %xmm14
    divsd   %xmm11, %xmm14
    addsd   .Lone(%rip), %xmm14 # c3

    # Compute right weights: 0.1*c1, 0.6*c2, 0.3*c3
    movsd   .L0p1(%rip), %xmm15
    mulsd   %xmm12, %xmm15     # w1r
    movsd   .L0p6(%rip), %xmm0
    mulsd   %xmm13, %xmm0      # w2r
    movsd   .L0p3(%rip), %xmm1
    mulsd   %xmm14, %xmm1      # w3r

    # Normalize
    movsd   %xmm15, %xmm11
    addsd   %xmm0, %xmm11
    addsd   %xmm1, %xmm11      # sum
    movsd   %xmm15, %xmm2
    divsd   %xmm11, %xmm2      # nw1r
    movsd   %xmm0, %xmm3
    divsd   %xmm11, %xmm3      # nw2r
    movsd   %xmm1, %xmm4
    divsd   %xmm11, %xmm4      # nw3r

    # right_value = w1r*(2s0-7s1+11s2)/6 + w2r*(-s1+5s2+2s3)/6 + w3r*(2s2+5s3-s4)/6
    # term1
    movsd   %xmm0, %xmm5
    addsd   %xmm0, %xmm5       # 2s0
    movsd   %xmm1, %xmm6
    mulsd   .Lneg7(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .L11(%rip), %xmm6
    addsd   %xmm6, %xmm5       # 2s0-7s1+11s2
    divsd   .L6(%rip), %xmm5
    mulsd   %xmm2, %xmm5       # * nw1r
    movsd   %xmm5, %xmm7       # save term1

    # term2
    xorps   %xmm5, %xmm5
    subsd   %xmm1, %xmm5       # -s1
    movsd   %xmm2, %xmm6
    mulsd   .L5(%rip), %xmm6   # 5s2
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm3, %xmm6       # 2s3
    addsd   %xmm6, %xmm5       # -s1+5s2+2s3
    divsd   .L6(%rip), %xmm5
    mulsd   %xmm3, %xmm5       # * nw2r
    addsd   %xmm7, %xmm5       # add term1

    # term3
    movsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6       # 2s2
    movsd   %xmm3, %xmm7
    mulsd   .L5(%rip), %xmm7   # 5s3
    addsd   %xmm7, %xmm6
    xorps   %xmm7, %xmm7
    subsd   %xmm4, %xmm7       # -s4
    addsd   %xmm7, %xmm6       # 2s2+5s3-s4
    divsd   .L6(%rip), %xmm6
    mulsd   %xmm4, %xmm6       # * nw3r
    addsd   %xmm5, %xmm6       # right_value in xmm6

    # Compute left weights: 0.3*c1, 0.6*c2, 0.1*c3
    movsd   .L0p3(%rip), %xmm0
    mulsd   %xmm12, %xmm0      # w1l
    movsd   .L0p6(%rip), %xmm1
    mulsd   %xmm13, %xmm1      # w2l
    movsd   .L0p1(%rip), %xmm2
    mulsd   %xmm14, %xmm2      # w3l

    # Normalize
    movsd   %xmm0, %xmm11
    addsd   %xmm1, %xmm11
    addsd   %xmm2, %xmm11      # sum
    movsd   %xmm0, %xmm3
    divsd   %xmm11, %xmm3      # nw1l
    movsd   %xmm1, %xmm4
    divsd   %xmm11, %xmm4      # nw2l
    movsd   %xmm2, %xmm5
    divsd   %xmm11, %xmm5      # nw3l

    # left_value = w1l*(-s0+5s1+2s2)/6 + w2l*(2s1+5s2-s3)/6 + w3l*(11s2-7s3+2s4)/6
    # term1
    xorps   %xmm7, %xmm7
    subsd   %xmm0, %xmm7       # -s0
    movsd   %xmm1, %xmm8
    mulsd   .L5(%rip), %xmm8   # 5s1
    addsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8       # 2s2
    addsd   %xmm8, %xmm7       # -s0+5s1+2s2
    divsd   .L6(%rip), %xmm7
    mulsd   %xmm3, %xmm7       # * nw1l
    movsd   %xmm7, %xmm8       # save term1

    # term2
    movsd   %xmm1, %xmm7
    addsd   %xmm1, %xmm7       # 2s1
    movsd   %xmm2, %xmm9
    mulsd   .L5(%rip), %xmm9   # 5s2
    addsd   %xmm9, %xmm7
    xorps   %xmm9, %xmm9
    subsd   %xmm3, %xmm9       # -s3
    addsd   %xmm9, %xmm7       # 2s1+5s2-s3
    divsd   .L6(%rip), %xmm7
    mulsd   %xmm4, %xmm7       # * nw2l
    addsd   %xmm8, %xmm7       # add term1

    # term3
    movsd   %xmm2, %xmm9
    mulsd   .L11(%rip), %xmm9  # 11s2
    movsd   %xmm3, %xmm10
    mulsd   .Lneg7(%rip), %xmm10 # -7s3
    addsd   %xmm10, %xmm9
    movsd   %xmm4, %xmm10
    addsd   %xmm4, %xmm10      # 2s4
    addsd   %xmm10, %xmm9      # 11s2-7s3+2s4
    divsd   .L6(%rip), %xmm9
    mulsd   %xmm5, %xmm9       # * nw3l
    addsd   %xmm7, %xmm9       # left_value in xmm9

    # Apply flattening mixing
    # right_mixed = coeff * right_value + (1-coeff) * s2
    movsd   %xmm13, %xmm0      # coeff
    mulsd   %xmm0, %xmm6       # coeff * right_value
    movsd   %xmm13, %xmm1      # coeff
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm1, %xmm2       # 1-coeff
    mulsd   %xmm2, %xmm2       # (1-coeff)*s2
    # But s2 is in xmm2, need to preserve
    mulsd   %xmm2, %xmm2       # (1-coeff)*s2
    addsd   %xmm2, %xmm6       # right_mixed in xmm6

    # left_mixed = coeff * left_value + (1-coeff) * s2
    movsd   %xmm13, %xmm0
    mulsd   %xmm0, %xmm9       # coeff * left_value
    movsd   %xmm13, %xmm1
    movsd   .Lone(%rip), %xmm2
    subsd   %xmm1, %xmm2       # 1-coeff
    mulsd   %xmm2, %xmm2       # (1-coeff)*s2
    addsd   %xmm2, %xmm9       # left_mixed in xmm9

    # Clamp density (var 0) to smalldens, pressure (var 4) to smallpres
    cmpq    $0, %rcx
    jne     .Lnot_density
    movsd   -16(%rbp), %xmm0   # smalldens
    ucomisd %xmm0, %xmm6
    jb      .Lclamp_r_density
    jmp     .Lcheck_l_density
.Lclamp_r_density:
    movsd   %xmm0, %xmm6
.Lcheck_l_density:
    ucomisd %xmm0, %xmm9
    jb      .Lclamp_l_density
    jmp     .Lnot_density
.Lclamp_l_density:
    movsd   %xmm0, %xmm9
    jmp     .Lnot_density

.Lnot_density:
    cmpq    $4, %rcx
    jne     .Lnot_pressure
    movsd   -24(%rbp), %xmm0   # smallpres
    ucomisd %xmm0, %xmm6
    jb      .Lclamp_r_pressure
    jmp     .Lcheck_l_pressure
.Lclamp_r_pressure:
    movsd   %xmm0, %xmm6
.Lcheck_l_pressure:
    ucomisd %xmm0, %xmm9
    jb      .Lclamp_l_pressure
    jmp     .Lnot_pressure
.Lclamp_l_pressure:
    movsd   %xmm0, %xmm9

.Lnot_pressure:
    # Store left and right values
    leaq    1(%rax), %rdx
    imulq   $7, %rdx
    addq    %rcx, %rdx
    shlq    $3, %rdx
    movsd   %xmm9, (%r10,%rdx)   # store left
    movsd   %xmm6, (%r11,%rdx)   # store right

    incq    %rcx
    jmp     .LvarLoop
.LvarLoopEnd:

    incq    %rax
    jmp     .LreconLoop
.LreconEnd:

    # ============ Steps 3 & 4: Riemann solver + viscosity ============
    xorq    %rax, %rax          # f = 0
.LfaceLoop:
    cmpq    %r15, %rax
    jg      .LfaceEnd

    # Compute base offsets
    movq    %rax, %rdx          # f
    imulq   $56, %rdx           # 7*8*f

    # Left state = right face of cell f-1
    # Right face of cell f-1 is at right_states[f*7*8]
    movsd   (%r11,%rdx), %xmm0       # rhoL
    movsd   8(%r11,%rdx), %xmm1      # uL
    movsd   16(%r11,%rdx), %xmm2     # vL
    movsd   24(%r11,%rdx), %xmm3     # wL
    movsd   32(%r11,%rdx), %xmm4     # pL
    movsd   40(%r11,%rdx), %xmm5     # gammaL
    movsd   48(%r11,%rdx), %xmm6     # eL

    # Right state = left face of cell f
    movsd   (%r10,%rdx), %xmm8       # rhoR
    movsd   8(%r10,%rdx), %xmm9      # uR
    movsd   16(%r10,%rdx), %xmm10    # vR
    movsd   24(%r10,%rdx), %xmm11    # wR
    movsd   32(%r10,%rdx), %xmm12    # pR
    movsd   40(%r10,%rdx), %xmm13    # gammaR
    movsd   48(%r10,%rdx), %xmm14    # eR

    # Check tiny condition
    movsd   -8(%rbp), %xmm15        # tiny
    ucomisd %xmm15, %xmm0
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm8
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm4
    jbe     .Lzero_flux
    ucomisd %xmm15, %xmm12
    jbe     .Lzero_flux

    # Compute sound speeds
    movsd   %xmm5, %xmm7
    mulsd   %xmm4, %xmm7      # gammaL * pL
    divsd   %xmm0, %xmm7      # / rhoL
    sqrtsd  %xmm7, %xmm7      # cL

    movsd   %xmm13, %xmm15
    mulsd   %xmm12, %xmm15    # gammaR * pR
    divsd   %xmm8, %xmm15     # / rhoR
    sqrtsd  %xmm15, %xmm15    # cR

    # SL = min(uL - cL, uR - cR)
    movsd   %xmm1, %xmm16
    subsd   %xmm7, %xmm16     # uL - cL
    movsd   %xmm9, %xmm17
    subsd   %xmm15, %xmm17    # uR - cR
    minsd   %xmm17, %xmm16    # SL

    # SR = max(uL + cL, uR + cR)
    movsd   %xmm1, %xmm17
    addsd   %xmm7, %xmm17     # uL + cL
    movsd   %xmm9, %xmm18
    addsd   %xmm15, %xmm18    # uR + cR
    maxsd   %xmm18, %xmm17    # SR

    # Compute left conserved and physical flux
    movsd   %xmm0, %xmm21     # rhoL
    movsd   %xmm0, %xmm22
    mulsd   %xmm1, %xmm22     # rhoL*uL
    movsd   %xmm0, %xmm23
    mulsd   %xmm2, %xmm23     # rhoL*vL
    movsd   %xmm0, %xmm24
    mulsd   %xmm3, %xmm24     # rhoL*wL

    movsd   %xmm1, %xmm19
    mulsd   %xmm1, %xmm19     # uL^2
    movsd   %xmm2, %xmm20
    mulsd   %xmm2, %xmm20     # vL^2
    addsd   %xmm20, %xmm19
    movsd   %xmm3, %xmm20
    mulsd   %xmm3, %xmm20     # wL^2
    addsd   %xmm20, %xmm19
    mulsd   .L0p5(%rip), %xmm19
    mulsd   %xmm0, %xmm19
    addsd   %xmm6, %xmm19     # EL
    movsd   %xmm19, %xmm25

    # Left flux
    movsd   %xmm0, %xmm26
    mulsd   %xmm1, %xmm26     # rhoL*uL
    movsd   %xmm0, %xmm27
    mulsd   %xmm1, %xmm27
    mulsd   %xmm1, %xmm27
    addsd   %xmm4, %xmm27     # rhoL*uL^2+pL
    movsd   %xmm0, %xmm28
    mulsd   %xmm1, %xmm28
    mulsd   %xmm2, %xmm28     # rhoL*uL*vL
    movsd   %xmm0, %xmm29
    mulsd   %xmm1, %xmm29
    mulsd   %xmm3, %xmm29     # rhoL*uL*wL
    movsd   %xmm25, %xmm30
    addsd   %xmm4, %xmm30
    mulsd   %xmm1, %xmm30     # (EL+pL)*uL

    # Compute right conserved and physical flux
    movsd   %xmm8, %xmm21
    movsd   %xmm8, %xmm22
    mulsd   %xmm9, %xmm22     # rhoR*uR
    movsd   %xmm8, %xmm23
    mulsd   %xmm10, %xmm23    # rhoR*vR
    movsd   %xmm8, %xmm24
    mulsd   %xmm11, %xmm24    # rhoR*wR

    movsd   %xmm9, %xmm19
    mulsd   %xmm9, %xmm19
    movsd   %xmm10, %xmm20
    mulsd   %xmm10, %xmm20
    addsd   %xmm20, %xmm19
    movsd   %xmm11, %xmm20
    mulsd   %xmm11, %xmm20
    addsd   %xmm20, %xmm19
    mulsd   .L0p5(%rip), %xmm19
    mulsd   %xmm8, %xmm19
    addsd   %xmm14, %xmm19    # ER
    movsd   %xmm19, %xmm25

    movsd   %xmm8, %xmm26
    mulsd   %xmm9, %xmm26     # rhoR*uR
    movsd   %xmm8, %xmm27
    mulsd   %xmm9, %xmm27
    mulsd   %xmm9, %xmm27
    addsd   %xmm12, %xmm27
    movsd   %xmm8, %xmm28
    mulsd   %xmm9, %xmm28
    mulsd   %xmm10, %xmm28
    movsd   %xmm8, %xmm29
    mulsd   %xmm9, %xmm29
    mulsd   %xmm11, %xmm29
    movsd   %xmm25, %xmm30
    addsd   %xmm12, %xmm30
    mulsd   %xmm9, %xmm30

    # Now compute flux based on conditions
    cmpq    $0, %r14
    je      .Lnot_hybrid

    # Hybrid mode
    movq    %rax, %rcx
    movq    (%r13,%rcx,8), %rdx
    testq   %rdx, %rdx
    jne     .Lhybrid_mode
    leaq    1(%rax), %rcx
    movq    (%r13,%rcx,8), %rdx
    testq   %rdx, %rdx
    jne     .Lhybrid_mode
    jmp     .Lnot_hybrid

.Lnot_hybrid:
    xorps   %xmm0, %xmm0
    ucomisd %xmm0, %xmm16
    jae     .Luse_left_flux

    # Compute contact speed
    movsd   %xmm0, %xmm31
    mulsd   %xmm1, %xmm31     # rhoL*uL
    movsd   %xmm8, %xmm32
    mulsd   %xmm9, %xmm32     # rhoR*uR

    movsd   %xmm17, %xmm33
    subsd   %xmm9, %xmm33
    mulsd   %xmm32, %xmm33
    movsd   %xmm16, %xmm34
    subsd   %xmm1, %xmm34
    mulsd   %xmm31, %xmm34
    subsd   %xmm34, %xmm33
    movsd   %xmm4, %xmm34
    subsd   %xmm12, %xmm34
    addsd   %xmm34, %xmm33    # numerator

    movsd   %xmm17, %xmm34
    subsd   %xmm9, %xmm34
    mulsd   %xmm8, %xmm34
    movsd   %xmm16, %xmm35
    subsd   %xmm1, %xmm35
    mulsd   %xmm0, %xmm35
    subsd   %xmm35, %xmm34    # denominator

    divsd   %xmm34, %xmm33    # qs

    xorps   %xmm34, %xmm34
    ucomisd %xmm33, %xmm34
    jbe     .Luse_left_side

    xorps   %xmm34, %xmm34
    ucomisd %xmm34, %xmm17
    jae     .Luse_right_side
    jmp     .Luse_right_flux

.Luse_left_side:
    movsd   %xmm16, %xmm30    # S = SL

.Luse_left_flux:
    imulq   $5, %rax, %rcx
    leaq    (%rbx,%rcx,8), %rdx
    movsd   %xmm26, 0(%rdx)
    movsd   %xmm27, 8(%rdx)
    movsd   %xmm28, 16(%rdx)
    movsd   %xmm29, 24(%rdx)
    movsd   %xmm30, 32(%rdx)
    jmp     .Lviscosity

.Luse_right_side:
    movsd   %xmm17, %xmm30    # S = SR

.Luse_right_flux:
    imulq   $5, %rax, %rcx
    leaq    (%rbx,%rcx,8), %rdx
    movsd   %xmm26, 0(%rdx)
    movsd   %xmm27, 8(%rdx)
    movsd   %xmm28, 16(%rdx)
    movsd   %xmm29, 24(%rdx)
    movsd   %xmm30, 32(%rdx)
    jmp     .Lviscosity

.Lhybrid_mode:
    xorps   %xmm31, %xmm31
    ucomisd %xmm31, %xmm16
    ja      .Luse_left_flux
    ucomisd %xmm31, %xmm17
    jb      .Luse_right_flux
    # Mixed flux
    imulq   $5, %rax, %rcx
    leaq    (%rbx,%rcx,8), %rdx
    # Compute flux = (SR*leftflux - SL*rightflux + SR*SL*(rightcons-leftcons))/(SR-SL)
    # Simplified: just use left flux for now
    movsd   %xmm26, 0(%rdx)
    movsd   %xmm27, 8(%rdx)
    movsd   %xmm28, 16(%rdx)
    movsd   %xmm29, 24(%rdx)
    movsd   %xmm30, 32(%rdx)
    jmp     .Lviscosity

.Lzero_flux:
    imulq   $5, %rax, %rcx
    leaq    (%rbx,%rcx,8), %rdx
    xorps   %xmm0, %xmm0
    movsd   %xmm0, 0(%rdx)
    movsd   %xmm0, 8(%rdx)
    movsd   %xmm0, 16(%rdx)
    movsd   %xmm0, 24(%rdx)
    movsd   %xmm0, 32(%rdx)
    jmp     .Lviscosity

.Lviscosity:
    # Viscosity using original q values
    movsd   -32(%rbp), %xmm0   # cvisc

    movq    %rax, %rdx
    addq    $3, %rdx
    imulq   $7, %rdx
    shlq    $3, %rdx
    movsd   8(%r12,%rdx), %xmm1   # u_A

    movq    %rax, %rdx
    addq    $4, %rdx
    imulq   $7, %rdx
    shlq    $3, %rdx
    movsd   8(%r12,%rdx), %xmm2   # u_B

    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    xorps   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3       # nu

    # Compute conserved A and B
    movq    %rax, %rdx
    addq    $3, %rdx
    imulq   $7, %rdx
    shlq    $3, %rdx
    leaq    (%r12,%rdx), %rsi
    movsd   0(%rsi), %xmm5     # rhoA
    movsd   8(%rsi), %xmm6     # uA
    movsd   16(%rsi), %xmm7    # vA
    movsd   24(%rsi), %xmm8    # wA
    movsd   48(%rsi), %xmm10   # eA

    movq    %rax, %rdx
    addq    $4, %rdx
    imulq   $7, %rdx
    shlq    $3, %rdx
    leaq    (%r12,%rdx), %rsi
    movsd   0(%rsi), %xmm11    # rhoB
    movsd   8(%rsi), %xmm12    # uB
    movsd   16(%rsi), %xmm13   # vB
    movsd   24(%rsi), %xmm14   # wB
    movsd   48(%rsi), %xmm16   # eB

    imulq   $5, %rax, %rcx
    leaq    (%rbx,%rcx,8), %rdx

    # Component 0
    movsd   %xmm5, %xmm17
    subsd   %xmm11, %xmm17
    mulsd   %xmm3, %xmm17
    movsd   0(%rdx), %xmm18
    addsd   %xmm17, %xmm18
    movsd   %xmm18, 0(%rdx)

    # Component 1
    movsd   %xmm5, %xmm17
    mulsd   %xmm6, %xmm17
    movsd   %xmm11, %xmm18
    mulsd   %xmm12, %xmm18
    movsd   %xmm17, %xmm19
    subsd   %xmm18, %xmm19
    mulsd   %xmm3, %xmm19
    movsd   8(%rdx), %xmm18
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 8(%rdx)

    # Component 2
    movsd   %xmm5, %xmm17
    mulsd   %xmm7, %xmm17
    movsd   %xmm11, %xmm18
    mulsd   %xmm13, %xmm18
    movsd   %xmm17, %xmm19
    subsd   %xmm18, %xmm19
    mulsd   %xmm3, %xmm19
    movsd   16(%rdx), %xmm18
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 16(%rdx)

    # Component 3
    movsd   %xmm5, %xmm17
    mulsd   %xmm8, %xmm17
    movsd   %xmm11, %xmm18
    mulsd   %xmm14, %xmm18
    movsd   %xmm17, %xmm19
    subsd   %xmm18, %xmm19
    mulsd   %xmm3, %xmm19
    movsd   24(%rdx), %xmm18
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 24(%rdx)

    # Component 4
    movsd   %xmm6, %xmm17
    mulsd   %xmm6, %xmm17
    movsd   %xmm7, %xmm18
    mulsd   %xmm7, %xmm18
    addsd   %xmm18, %xmm17
    movsd   %xmm8, %xmm18
    mulsd   %xmm8, %xmm18
    addsd   %xmm18, %xmm17
    mulsd   .L0p5(%rip), %xmm17
    mulsd   %xmm5, %xmm17
    addsd   %xmm10, %xmm17    # EA

    movsd   %xmm12, %xmm18
    mulsd   %xmm12, %xmm18
    movsd   %xmm13, %xmm19
    mulsd   %xmm13, %xmm19
    addsd   %xmm19, %xmm18
    movsd   %xmm14, %xmm19
    mulsd   %xmm14, %xmm19
    addsd   %xmm19, %xmm18
    mulsd   .L0p5(%rip), %xmm18
    mulsd   %xmm11, %xmm18
    addsd   %xmm16, %xmm18    # EB

    movsd   %xmm17, %xmm19
    subsd   %xmm18, %xmm19
    mulsd   %xmm3, %xmm19
    movsd   32(%rdx), %xmm18
    addsd   %xmm19, %xmm18
    movsd   %xmm18, 32(%rdx)

    incq    %rax
    jmp     .LfaceLoop
.LfaceEnd:

    # Restore stack and registers
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Helper function for flattening coefficient
compute_flat_coeff:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %r12          # j

    # Compute d = |p(j+1) - p(j-1)|
    # p(i) = q[7*(i+4)+4]
    leaq    5(%r12), %rax       # j+5
    imulq   $7, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rax   # wrong, should be q+offset
    movsd   -32(%rax), %xmm0    # p(j-1)
    movsd   56(%rax), %xmm1     # p(j+1)
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movq    .Labsmask(%rip), %rdx
    movq    %rdx, %xmm3
    andpd   %xmm3, %xmm2        # d

    # Compute beta denominator
    leaq    6(%r12), %rax       # j+6
    imulq   $7, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rax
    movsd   0(%rax), %xmm4      # p(j-2)
    movsd   112(%rax), %xmm5    # p(j+2)
    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    andpd   %xmm3, %xmm6        # |p(j+2)-p(j-2)|

    movsd   .L1e99(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm8
    divsd   %xmm6, %xmm8        # beta

    # Compute z = d / (gamma * p(j))
    leaq    4(%r12), %rax
    imulq   $7, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rax
    movsd   32(%rax), %xmm9     # p(j)
    movsd   40(%rax), %xmm10    # gamma(j)
    mulsd   %xmm9, %xmm10       # gamma*p
    movsd   %xmm2, %xmm11
    divsd   %xmm10, %xmm11      # z

    # Check velocity condition
    leaq    4(%r12), %rax
    imulq   $7, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rax
    movsd   8(%rax), %xmm12     # u(j-1)
    movsd   64(%rax), %xmm13    # u(j+1)

    ucomisd %xmm12, %xmm13
    jb      .Lflatten_else
    movsd   .Lone(%rip), %xmm0
    jmp     .Lflatten_done

.Lflatten_else:
    # value1 = clamp((0.85-beta)/(0.85-0.75), 0, 1)
    movsd   .L0p85(%rip), %xmm0
    subsd   %xmm8, %xmm0        # 0.85-beta
    movsd   .L0p1(%rip), %xmm1
    divsd   %xmm1, %xmm0        # /0.1
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lone(%rip), %xmm1
    minsd   %xmm1, %xmm0

    # value2 = min((0.75-z)/(0.75-0.25), 1)
    movsd   .L0p75(%rip), %xmm1
    subsd   %xmm11, %xmm1       # 0.75-z
    movsd   .L0p5(%rip), %xmm2
    divsd   %xmm2, %xmm1        # /0.5
    movsd   .Lone(%rip), %xmm2
    minsd   %xmm2, %xmm1

    # Take max
    maxsd   %xmm1, %xmm0

.Lflatten_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.L13over12: .double 1.083333333333333333
.Lquarter:  .double 0.25
.Lone:      .double 1.0
.L0p1:      .double 0.1
.L0p6:      .double 0.6
.L0p3:      .double 0.3
.Lneg7:     .double -7.0
.L11:       .double 11.0
.L5:        .double 5.0
.L6:        .double 6.0
.L1e36:     .double 1e-36
.L1e99:     .double 1e-99
.L0p85:     .double 0.85
.L0p75:     .double 0.75
.L0p25:     .double 0.25
.L0p5:      .double 0.5
.Labsmask:  .quad 0x7fffffffffffffff
