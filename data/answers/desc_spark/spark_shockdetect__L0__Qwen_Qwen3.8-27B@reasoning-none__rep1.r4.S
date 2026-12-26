.text
.globl spark_shockdetect
.type spark_shockdetect, @function
.p2align 4

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# n    -> %rdi
# q    -> %rsi
# tiny -> %xmm0
# shock-> %rdx

spark_shockdetect:
    # Prologue: align stack to 16 bytes
    pushq   %rbp
    movq    %rsp, %rbp
    andq    $-16, %rsp          # align rsp to 16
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
    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # q
    movq    %rdx, %r13          # shock

    # Reserve space for tiny and other temporaries on stack
    subq    $48, %rsp
    movsd   %xmm0, 40(%rsp)     # save tiny

    # Outer loop: for (long i = 0; i < n; i++)
    xorl    %r14d, %r14d        # i = 0

.Louter:
    cmpq    %rbx, %r14
    jge     .Ldone

    # minp = DBL_MAX, minc = DBL_MAX
    movsd   .Ldbl_max(%rip), %xmm0   # minp
    movsd   .Ldbl_max(%rip), %xmm1   # minc

    # Compute base for cell i-1: q + 56 * i
    movq    %r14, %r15
    leaq    (%r15, %r15, 8), %r15    # r15 = i * 9
    imulq   $56, %r15                 # r15 = 56 * i
    leaq    (%r12, %r15), %r15        # r15 = q + 56*i (cell i-1 base)

    # --- Process cell i-1 ---
    movsd   0(%r15),  %xmm4           # dens
    movsd   32(%r15), %xmm2           # p
    movsd   40(%r15), %xmm3           # gamma
    movsd   40(%rsp), %xmm5           # tiny
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_1
    mulsd   %xmm2, %xmm3              # gamma * p
    divsd   %xmm4, %xmm3              # (gamma*p) / dens
    sqrtsd  %xmm3, %xmm3              # c
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1
    jmp     .Lcell1_done
.Luse_tiny_1:
    movsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1

.Lcell1_done:
    # --- Process cell i (base = r15 + 56) ---
    leaq    56(%r15), %r15
    movsd   0(%r15),  %xmm4
    movsd   32(%r15), %xmm2
    movsd   40(%r15), %xmm3
    movsd   40(%rsp), %xmm5
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_2
    mulsd   %xmm2, %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1
    jmp     .Lcell2_done
.Luse_tiny_2:
    movsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1

.Lcell2_done:
    # --- Process cell i+1 (base = r15 + 56) ---
    leaq    56(%r15), %r15
    movsd   0(%r15),  %xmm4
    movsd   32(%r15), %xmm2
    movsd   40(%r15), %xmm3
    movsd   40(%rsp), %xmm5
    comisd  %xmm5, %xmm4
    jbe     .Luse_tiny_3
    mulsd   %xmm2, %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1
    jmp     .Lcell3_done
.Luse_tiny_3:
    movsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm3
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm2, %xmm0
    minsd   %xmm3, %xmm1

.Lcell3_done:
    # r15 now points to cell i+1 base
    # cell i-1 base = r15 - 112
    # cell i+1 base = r15

    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    # VELX at offset 8
    subq    $112, %r15                # r15 = cell i-1 base
    movsd   8(%r15), %xmm2            # velx_i_minus_1
    leaq    112(%r15), %r15           # r15 = cell i+1 base
    movsd   8(%r15), %xmm3            # velx_i_plus_1
    subsd   %xmm2, %xmm3              # velx_plus - velx_minus
    mulsd   .Lhalf(%rip), %xmm3       # divv

    # gradp = 0.5 * (Q(i+1, PRES) - Q(i-1, PRES))
    # PRES at offset 32
    subq    $112, %r15                # r15 = cell i-1 base
    movsd   32(%r15), %xmm4           # pres_i_minus_1
    leaq    112(%r15), %r15           # r15 = cell i+1 base
    movsd   32(%r15), %xmm5           # pres_i_plus_1
    subsd   %xmm4, %xmm5              # pres_plus - pres_minus
    mulsd   .Lhalf(%rip), %xmm5       # gradp
    andpd   .Labs_mask(%rip), %xmm5   # abs(gradp)

    # Condition 1: gradp >= 0.5 * minp
    mulsd   .Lhalf(%rip), %xmm0       # 0.5 * minp
    comisd  %xmm0, %xmm5              # gradp vs 0.5*minp
    jb      .Lno_shock

    # Condition 2: -(0.1 * minc) >= divv
    mulsd   .Lone_tenth(%rip), %xmm1  # 0.1 * minc
    xorpd   .Lneg_mask(%rip), %xmm1   # -0.1 * minc
    comisd  %xmm3, %xmm1              # -0.1*minc vs divv
    jb      .Lno_shock

    # shock[i] = 1
    leaq    (%r13, %r14, 8), %r15
    movl    $1, (%r15)
    jmp     .Lnext_i

.Lno_shock:
    leaq    (%r13, %r14, 8), %r15
    movl    $0, (%r15)

.Lnext_i:
    incq    %r14
    jmp     .Louter

.Ldone:
    addq    $48, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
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
