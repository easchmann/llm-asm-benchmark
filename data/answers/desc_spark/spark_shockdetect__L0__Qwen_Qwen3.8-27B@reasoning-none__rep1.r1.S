    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
    .p2align 4

    # void spark_shockdetect(long n, const double *q, double tiny, long *shock)
    #
    # System V AMD64 ABI:
    #   n    -> %rdi
    #   q    -> %rsi
    #   tiny -> %xmm0
    #   shock-> %rdx
    #
    # Memory layout:
    #   q holds (n+2) cells numbered -1 to n+0
    #   7 doubles per cell: DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE
    #   Q(i, v) = q[7 * (i + 1) + v]
    #   So cell i starts at byte offset 7*8*(i+1) = 56*(i+1) from q
    #
    # For i in [0, n-1]:
    #   minp = min over ii in {i-1, i, i+1} of Q(ii, PRES)
    #   minc = min over ii in {i-1, i, i+1} of sound(ii)
    #   divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    #   gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    #   gradp = abs(gradp)
    #   shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)

spark_shockdetect:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    # 8 pushes = 64 bytes. rsp was 16-aligned, still 16-aligned.

    # Save arguments
    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # q
    movq    %rdx, %r13      # shock
    # tiny is in %xmm0

    # Save tiny on stack for repeated use
    # Current rsp is 16-aligned
    subq    $32, %rsp        # more space, keep alignment
    movsd   %xmm0, 16(%rsp)  # save tiny at rsp+16

    # Outer loop: for (long i = 0; i < n; i++)
    xorl    %r14d, %r14d     # i = 0

.Louter:
    cmpq    %rbx, %r14
    jge     .Ldone

    # minp = DBL_MAX, minc = DBL_MAX
    movsd   .Ldbl_max(%rip), %xmm0   # minp
    movsd   .Ldbl_max(%rip), %xmm1   # minc

    # For ii in {i-1, i, i+1}, compute p = Q(ii,PRES), c = sound(ii)
    # Cell ii base address: q + 56 * (ii + 1)
    # For ii = i-1: base = q + 56*i
    # For ii = i:   base = q + 56*(i+1)
    # For ii = i+1: base = q + 56*(i+2)

    # Compute base for cell i-1: q + 56*i
    # 56*i: use imul to multiply i by 56
    movq    %r14, %r15
    leaq    (%r15, %r15, 8), %r15    # r15 = i * 9
    imulq   $56, %r15                 # r15 = 56*i
    leaq    (%r12, %r15), %r15        # r15 = q + 56*i = cell i-1 base

    # --- Process cell i-1 (base in %r15) ---
    movsd   32(%r15), %xmm2           # p = PRES at offset 4*8=32
    movsd   40(%r15), %xmm3           # gamma at offset 5*8=40
    movsd   0(%r15),  %xmm4           # dens at offset 0
    movsd   16(%rsp), %xmm5           # tiny
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_1              # if dens <= tiny, use tiny
    jmp     .Ldens_done_1
.Luse_tiny_1:
    movsd   %xmm5, %xmm4
.Ldens_done_1:
    # c = sqrt(gamma * p / dens_or_tiny)
    mulsd   %xmm2, %xmm3              # gamma * p
    divsd   %xmm4, %xmm3              # (gamma*p) / r
    sqrtsd  %xmm3, %xmm3              # c
    # minp = min(minp, p)
    minsd   %xmm2, %xmm0
    # minc = min(minc, c)
    minsd   %xmm3, %xmm1

    # --- Process cell i (base = r15 + 56) ---
    leaq    56(%r15), %r15            # r15 = cell i base
    movsd   32(%r15), %xmm2           # p
    movsd   40(%r15), %xmm3           # gamma
    movsd   0(%r15),  %xmm4           # dens
    movsd   16(%rsp), %xmm5           # tiny
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_2
    jmp     .Ldens_done_2
.Luse_tiny_2:
    movsd   %xmm5, %xmm4
.Ldens_done_2:
    mulsd   %xmm2, %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1

    # --- Process cell i+1 (base = r15 + 56) ---
    leaq    56(%r15), %r15            # r15 = cell i+1 base
    movsd   32(%r15), %xmm2           # p
    movsd   40(%r15), %xmm3           # gamma
    movsd   0(%r15),  %xmm4           # dens
    movsd   16(%rsp), %xmm5           # tiny
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_3
    jmp     .Ldens_done_3
.Luse_tiny_3:
    movsd   %xmm5, %xmm4
.Ldens_done_3:
    mulsd   %xmm2, %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1

    # Now compute divv and gradp
    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    #
    # cell i-1 base: q + 56*i
    # cell i+1 base: q + 56*(i+2)
    #
    # We have r15 = cell i+1 base
    # cell i-1 base = r15 - 112

    subq    $112, %r15                # r15 = cell i-1 base (q + 56*i)

    # Q(i-1, VELX) at offset 1*8 = 8
    movsd   8(%r15), %xmm2            # velx_i_minus_1
    # Q(i+1, VELX): cell i+1 base = r15 + 112
    leaq    112(%r15), %r15           # r15 = cell i+1 base again
    movsd   8(%r15), %xmm3            # velx_i_plus_1

    # divv = 0.5 * (velx_plus - velx_minus)
    subsd   %xmm2, %xmm3              # velx_plus - velx_minus
    movsd   .Lhalf(%rip), %xmm2
    mulsd   %xmm2, %xmm3              # divv in xmm3

    # gradp = 0.5 * (pres_plus - pres_minus)
    # Q(i-1, PRES): need cell i-1 base = r15 - 112
    subq    $112, %r15                # r15 = cell i-1 base
    movsd   32(%r15), %xmm4           # pres_i_minus_1
    # Q(i+1, PRES): cell i+1 base = r15 + 112
    leaq    112(%r15), %r15
    movsd   32(%r15), %xmm5           # pres_i_plus_1

    # gradp = 0.5 * (pres_plus - pres_minus)
    subsd   %xmm4, %xmm5              # pres_plus - pres_minus
    movsd   .Lhalf(%rip), %xmm4
    mulsd   %xmm4, %xmm5              # gradp in xmm5

    # gradp = abs(gradp)
    # If gradp < 0, negate
    comisd  .Lzero(%rip), %xmm5
    jge     .Lgradp_done
    movsd   .Lneg_one(%rip), %xmm4
    mulsd   %xmm4, %xmm5              # gradp = -gradp
.Lgradp_done:

    # Condition 1: gradp >= 0.5 * minp
    # 0.5 * minp
    movsd   .Lhalf(%rip), %xmm2
    mulsd   %xmm0, %xmm2              # xmm2 = 0.5 * minp
    # gradp >= 0.5*minp?
    comisd  %xmm2, %xmm5              # xmm5 (gradp) >= xmm2 (0.5*minp)?
    jb      .Lno_shock                # if gradp < 0.5*minp, no shock

    # Condition 2: -(0.1 * minc) >= divv
    # 0.1 * minc
    movsd   .Lone_tenth(%rip), %xmm2
    mulsd   %xmm1, %xmm2              # xmm2 = 0.1 * minc
    # -(0.1 * minc)
    movsd   .Lneg_one(%rip), %xmm4
    mulsd   %xmm4, %xmm2              # xmm2 = -0.1 * minc
    # -(0.1*minc) >= divv? i.e. xmm2 >= xmm3
    comisd  %xmm3, %xmm2
    jb      .Lno_shock

    # Both conditions true: shock[i] = 1
    movq    $1, %rax
    leaq    (%r13, %r14, 8), %r15
    movq    %rax, (%r15)
    jmp     .Lnext_i

.Lno_shock:
    # shock[i] = 0
    leaq    (%r13, %r14, 8), %r15
    xorl    %rax, %rax
    movq    %rax, (%r15)

.Lnext_i:
    incq    %r14
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.Ldbl_max:
    .double 1.7976931348623157e+308
.Lhalf:
    .double 0.5
.Lzero:
    .double 0.0
.Lone_tenth:
    .double 0.1
.Lneg_one:
    .double -1.0
    .section .text

