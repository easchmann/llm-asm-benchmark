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
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # q
    movq    %rdx, %r13      # shock
    # tiny is in %xmm0

    # Save tiny on stack for repeated use
    # Current rsp: after 9 pushes (rbp, rbx, r12-r15, r8-r11) = 9*8 = 72 bytes
    # rsp was 16-aligned before push, now rsp-72, which is still 16-aligned
    subq    $32, %rsp
    movsd   %xmm0, 16(%rsp)  # save tiny at rsp+16

    # Outer loop: for (long i = 0; i < n; i++)
    xorl    %r14d, %r14d     # i = 0

.Louter:
    cmpq    %rbx, %r14
    jge     .Ldone

    # minp = DBL_MAX, minc = DBL_MAX
    movsd   .Ldbl_max(%rip), %xmm0   # minp
    movsd   .Ldbl_max(%rip), %xmm1   # minc

    # Compute base for cell i-1: q + 56*i
    # 56*i: i * 56
    movq    %r14, %r15
    leaq    (%r15, %r15, 8), %r15    # r15 = i * 9
    imulq   $56, %r15                 # r15 = 56*i
    leaq    (%r12, %r15), %r15        # r15 = q + 56*i = cell i-1 base

    # --- Process cell i-1 (base in %r15) ---
    # DENS at offset 0, PRES at offset 32, GAMC at offset 40
    movsd   0(%r15),  %xmm4           # dens
    movsd   32(%r15), %xmm2           # p = PRES
    movsd   40(%r15), %xmm3           # gamma
    movsd   16(%rsp), %xmm5           # tiny
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_1              # if dens <= tiny, use tiny
.Ldens_done_1:
    # c = sqrt(gamma * p / r) where r = dens or tiny
    mulsd   %xmm2, %xmm3              # gamma * p
    divsd   %xmm4, %xmm3              # (gamma*p) / r
    sqrtsd  %xmm3, %xmm3              # c
    # minp = min(minp, p)
    minsd   %xmm2, %xmm0
    # minc = min(minc, c)
    minsd   %xmm3, %xmm1
    jmp     .Lcell1_done
.Luse_tiny_1:
    movsd   %xmm5, %xmm4             # r = tiny
    jmp     .Ldens_done_1

.Lcell1_done:
    # --- Process cell i (base = previous + 56) ---
    leaq    56(%r15), %r15            # r15 = cell i base
    movsd   0(%r15),  %xmm4           # dens
    movsd   32(%r15), %xmm2           # p = PRES
    movsd   40(%r15), %xmm3           # gamma
    movsd   16(%rsp), %xmm5           # tiny
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_2
.Ldens_done_2:
    mulsd   %xmm2, %xmm3              # gamma * p
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1
    jmp     .Lcell2_done
.Luse_tiny_2:
    movsd   %xmm5, %xmm4
    jmp     .Ldens_done_2

.Lcell2_done:
    # --- Process cell i+1 (base = previous + 56) ---
    leaq    56(%r15), %r15            # r15 = cell i+1 base
    movsd   0(%r15),  %xmm4           # dens
    movsd   32(%r15), %xmm2           # p = PRES
    movsd   40(%r15), %xmm3           # gamma
    movsd   16(%rsp), %xmm5           # tiny
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_3
.Ldens_done_3:
    mulsd   %xmm2, %xmm3              # gamma * p
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1
    jmp     .Lcell3_done
.Luse_tiny_3:
    movsd   %xmm5, %xmm4
    jmp     .Ldens_done_3

.Lcell3_done:
    # Now r15 = cell i+1 base
    # cell i-1 base = r15 - 112
    # cell i+1 base = r15

    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX is at offset 8
    # Q(i-1, VELX): cell i-1 base = r15 - 112, offset 8
    # Q(i+1, VELX): cell i+1 base = r15, offset 8

    subq    $112, %r15                # r15 = cell i-1 base
    movsd   8(%r15), %xmm2            # velx_i_minus_1
    leaq    112(%r15), %r15           # r15 = cell i+1 base
    movsd   8(%r15), %xmm3            # velx_i_plus_1

    # divv = 0.5 * (velx_plus - velx_minus)
    subsd   %xmm2, %xmm3              # velx_plus - velx_minus
    mulsd   .Lhalf(%rip), %xmm3       # divv in xmm3

    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # PRES is at offset 32
    subq    $112, %r15                # r15 = cell i-1 base
    movsd   32(%r15), %xmm4           # pres_i_minus_1
    leaq    112(%r15), %r15           # r15 = cell i+1 base
    movsd   32(%r15), %xmm5           # pres_i_plus_1

    # gradp = 0.5 * (pres_plus - pres_minus)
    subsd   %xmm4, %xmm5              # pres_plus - pres_minus
    mulsd   .Lhalf(%rip), %xmm5       # gradp in xmm5

    # gradp = abs(gradp)
    andpd   .Labs_mask(%rip), %xmm5

    # Condition 1: gradp >= 0.5 * minp
    mulsd   .Lhalf(%rip), %xmm0       # 0.5 * minp in xmm0
    # gradp >= 0.5*minp?
    comisd  %xmm0, %xmm5              # xmm5 (gradp) >= xmm0 (0.5*minp)?
    jb      .Lno_shock                # if gradp < 0.5*minp, no shock

    # Condition 2: -(0.1 * minc) >= divv
    # 0.1 * minc
    mulsd   .Lone_tenth(%rip), %xmm1  # 0.1 * minc in xmm1
    # negate
    xorpd   .Lneg_mask(%rip), %xmm1   # -0.1 * minc
    # -(0.1*minc) >= divv? i.e. xmm1 >= xmm3
    comisd  %xmm3, %xmm1
    jb      .Lno_shock

    # Both conditions true: shock[i] = 1
    leaq    (%r13, %r14, 8), %r15
    movl    $1, (%r15)
    jmp     .Lnext_i

.Lno_shock:
    # shock[i] = 0
    leaq    (%r13, %r14, 8), %r15
    xorl    %eax, %eax
    movl    %eax, (%r15)

.Lnext_i:
    incq    %r14
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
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
.Lone_tenth:
    .double 0.1
.Labs_mask:
    .long 0
    .long 0x7fffffff
    .long 0
    .long 0x7fffffff
.Lneg_mask:
    .long 0
    .long 0x80000000
    .long 0
    .long 0x80000000
    .section .text
