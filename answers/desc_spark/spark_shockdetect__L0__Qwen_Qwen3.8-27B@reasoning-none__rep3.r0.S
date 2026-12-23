    .text
    .globl spark_shockdetect
    .p2align 4

    .LC_DBL_MAX:
    .quad 179769313486231570814527423731704356798070567525844996598917476803157260780028538760589558632766878171540458953514382464234321326889464182768467546703537516986049910576551282076245490090389328944075868508455133942304583236903222948165808559332123348274797826204144723168738177180919299881250404026184124858368.0

    .LC_0p5:
    .quad 4598352683868822316  # 0.5 in double precision

    .LC_0p1:
    .quad 4590589347871239610  # 0.1 in double precision

    .LC_0p5b:
    .long 1061109567
    .long 1061109567
    .long 1061109567
    .long 1061109567
    .long 1061109567
    .long 1061109567
    .long 1061109567
    .long 1061109567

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
    movapd  %xmm0, %xmm15   # %xmm15 = tiny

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
    # First, compute denom = DENS > tiny ? DENS : tiny
    # Compare DENS with tiny
    movsd   %xmm2, %xmm3
    ucomisd %xmm15, %xmm3   # Compare DENS with tiny
    jc      .Ldens_less_than_tiny
    # DENS >= tiny, use DENS
    movsd   %xmm2, %xmm3
    jmp     .Lcomputed_denom
.Ldens_less_than_tiny:
    # DENS < tiny, use tiny
    movsd   %xmm15, %xmm3

.Lcomputed_denom:
    # Compute numerator = GAMC * PRES
    mulsd   %xmm0, %xmm1    # %xmm1 = GAMC * PRES
    # Compute ratio = numerator / denom
    divsd   %xmm3, %xmm1    # %xmm1 = GAMC * PRES / denom
    # Compute c = sqrt(ratio)
    sqrtsd  %xmm1, %xmm1    # %xmm1 = c

    # Update minc = min(minc, c)
    minsd   %xmm1, %xmm7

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
    movapd  .LC_0p5b, %xmm1
    mulsd   %xmm1, %xmm0    # divv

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
    movapd  .LC_0p5b, %xmm1
    mulsd   %xmm1, %xmm2    # 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))

    # gradp = gradp < 0 ? -gradp : gradp  (i.e., abs)
    # Check if gradp < 0 by examining sign bit
    # Use ucomisd with 0
    xorpd   %xmm1, %xmm1    # zero
    ucomisd %xmm1, %xmm2    # Compare gradp with 0
    jae     .Lgradp_nonneg
    # gradp < 0, negate
    xorpd   %xmm1, %xmm1
    subsd   %xmm2, %xmm1    # -gradp
    movapd  %xmm1, %xmm2
.Lgradp_nonneg:
    # %xmm2 = gradp (absolute value)

    # Condition: (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)
    # First compute 0.5 * minp
    movapd  .LC_0p5b, %xmm1
    mulsd   %xmm6, %xmm1    # 0.5 * minp

    # Check gradp >= 0.5*minp
    ucomisd %xmm1, %xmm2
    jb      .Lcond1_false   # If gradp < 0.5*minp, condition is false

    # Compute 0.1 * minc
    movapd  .LC_0p1, %xmm1
    mulsd   %xmm7, %xmm1    # 0.1 * minc
    # Negate: -(0.1*minc)
    xorpd   %xmm2, %xmm2
    subsd   %xmm1, %xmm2    # Wait, this is wrong. Let me use a different register.

    # Let me use %xmm3 for this
    movapd  .LC_0p1, %xmm3
    mulsd   %xmm7, %xmm3    # 0.1 * minc
    # Negate
    movsd   $0x8000000000000000, %rax
    movq    %rax, %xmm1
    andpd   %xmm1, %xmm3    # Flip sign of 0.1*minc to get -(0.1*minc)

    # Check -(0.1*minc) >= divv
    # %xmm3 = -(0.1*minc), %xmm0 = divv
    ucomisd %xmm0, %xmm3
    jb      .Lcond1_false   # If -(0.1*minc) < divv, condition is false

    # Both conditions true
    movq    $1, %r8
    movq    %r8, (%r14, %rax*8)
    addq    $1, %rax
    jmp     .Louter_loop

.Lcond1_false:
    movq    $0, %r8
    movq    %r8, (%r14, %rax*8)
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
