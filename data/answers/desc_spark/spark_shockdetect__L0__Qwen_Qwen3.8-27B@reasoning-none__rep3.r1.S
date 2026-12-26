    .text
    .globl spark_shockdetect
    .p2align 4

    # DBL_MAX = 1.7976931348623157e+308
    # In IEEE 754: 0x7FEFFFFFFFFFFFFF
    .LC_DBL_MAX:
    .quad 0x7FEFFFFFFFFFFFFF

    # 0.5 in double: 0x3FE0000000000000
    .LC_0p5:
    .quad 0x3FE0000000000000

    # 0.1 in double: 0x3FB999999999999A
    .LC_0p1:
    .quad 0x3FB999999999999A

    # Sign bit mask for double: 0x8000000000000000
    .LC_SIGN_MASK:
    .quad 0x8000000000000000

spark_shockdetect:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # q
    movq    %rdx, %r14      # shock
    # tiny is in %xmm0

    # Save tiny
    movsd   %xmm0, %xmm15   # %xmm15 = tiny

    # Load constants
    movapd  .LC_0p5, %xmm10   # 0.5
    movapd  .LC_0p1, %xmm11   # 0.1
    movsd   .LC_SIGN_MASK, %xmm12  # sign mask

    movq    $0, %rax        # i = 0

.Louter_loop:
    cmpq    %rax, %r12
    jge     .Louter_done

    # Initialize minp = DBL_MAX, minc = DBL_MAX
    movapd  .LC_DBL_MAX, %xmm6
    movapd  .LC_DBL_MAX, %xmm7

    # ii from i-1 to i+1
    movq    %rax, %rcx
    subq    $1, %rcx

.Linner_loop:
    # Compute offset for cell ii: 56 * (ii + 1)
    movq    %rcx, %r8
    addq    $1, %r8
    imulq   $56, %r8
    leaq    (%r13, %r8), %r9

    # Load values
    movsd   32(%r9), %xmm0  # PRES
    movsd   40(%r9), %xmm1  # GAMC
    movsd   0(%r9), %xmm2   # DENS

    # Compute sound = sqrt(GAMC * PRES / (DENS > tiny ? DENS : tiny))
    # Compare DENS with tiny
    movsd   %xmm2, %xmm3
    ucomisd %xmm15, %xmm3   # Compare DENS with tiny
    jae     .Ldens_ge_tiny
    # DENS < tiny, use tiny
    movsd   %xmm15, %xmm3
    jmp     .Lcomputed_denom
.Ldens_ge_tiny:
    # DENS >= tiny, use DENS
    movsd   %xmm2, %xmm3

.Lcomputed_denom:
    # Compute numerator = GAMC * PRES
    movsd   %xmm0, %xmm1
    mulsd   %xmm0, %xmm1    # Wait, I need GAMC * PRES. Let me redo.
    # %xmm1 = GAMC, %xmm0 = PRES
    # I need GAMC * PRES
    movsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm4    # %xmm4 = PRES * GAMC
    # Compute ratio = numerator / denom
    divsd   %xmm3, %xmm4    # %xmm4 = GAMC * PRES / denom
    # Compute c = sqrt(ratio)
    sqrtsd  %xmm4, %xmm4    # %xmm4 = c

    # Update minc = min(minc, c)
    minsd   %xmm4, %xmm7

    # Update minp = min(minp, PRES)
    minsd   %xmm0, %xmm6

    addq    $1, %rcx
    movq    %rax, %r10
    addq    $1, %r10
    cmpq    %rcx, %r10
    jle     .Linner_loop

    # Compute divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # Q(i+1, VELX): offset = 56*(i+2) + 8
    movq    %rax, %r8
    addq    $2, %r8
    imulq   $56, %r8
    leaq    (%r13, %r8), %r9
    movsd   8(%r9), %xmm0   # Q(i+1, VELX)

    # Q(i-1, VELX): offset = 56*i + 8
    movq    %rax, %r8
    imulq   $56, %r8
    leaq    (%r13, %r8), %r9
    movsd   8(%r9), %xmm1   # Q(i-1, VELX)

    subsd   %xmm1, %xmm0    # Q(i+1, VELX) - Q(i-1, VELX)
    mulsd   %xmm10, %xmm0   # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))

    # Compute gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # Q(i+1, PRES): offset = 56*(i+2) + 32
    movq    %rax, %r8
    addq    $2, %r8
    imulq   $56, %r8
    leaq    (%r13, %r8), %r9
    movsd   32(%r9), %xmm2  # Q(i+1, PRES)

    # Q(i-1, PRES): offset = 56*i + 32
    movq    %rax, %r8
    imulq   $56, %r8
    leaq    (%r13, %r8), %r9
    movsd   32(%r9), %xmm3  # Q(i-1, PRES)

    subsd   %xmm3, %xmm2    # Q(i+1, PRES) - Q(i-1, PRES)
    mulsd   %xmm10, %xmm2   # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))

    # gradp = abs(gradp)
    # Check if gradp < 0 by examining sign bit
    # Use AND with sign mask
    movsd   %xmm2, %xmm4
    andpd   %xmm12, %xmm4   # Extract sign bit
    xorpd   %xmm5, %xmm5    # Zero for comparison
    ucomisd %xmm5, %xmm4
    jae     .Lgradp_nonneg
    # gradp < 0, negate
    xorpd   %xmm5, %xmm5
    subsd   %xmm2, %xmm5    # -gradp
    movapd  %xmm5, %xmm2
.Lgradp_nonneg:
    # %xmm2 = gradp (absolute value)

    # Condition: (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)
    # First compute 0.5 * minp
    movsd   %xmm6, %xmm1
    mulsd   %xmm10, %xmm1   # 0.5 * minp

    # Check gradp >= 0.5*minp
    ucomisd %xmm1, %xmm2
    jb      .Lcond_false    # If gradp < 0.5*minp, condition is false

    # Compute 0.1 * minc
    movsd   %xmm7, %xmm1
    mulsd   %xmm11, %xmm1   # 0.1 * minc
    # Negate: -(0.1*minc)
    movsd   %xmm1, %xmm3
    andpd   %xmm12, %xmm3   # Extract sign
    orpd    %xmm3, %xmm1    # Flip sign bit

    # Check -(0.1*minc) >= divv
    # %xmm1 = -(0.1*minc), %xmm0 = divv
    ucomisd %xmm0, %xmm1
    jb      .Lcond_false    # If -(0.1*minc) < divv, condition is false

    # Both conditions true
    movq    $1, (%r14, %rax*8)
    addq    $1, %rax
    jmp     .Louter_loop

.Lcond_false:
    movq    $0, (%r14, %rax*8)
    addq    $1, %rax
    jmp     .Louter_loop

.Louter_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
