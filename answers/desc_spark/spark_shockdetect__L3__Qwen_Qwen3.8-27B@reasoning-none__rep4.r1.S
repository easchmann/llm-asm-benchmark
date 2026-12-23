    .text
    .globl spark_shockdetect
    .type  spark_shockdetect, @function

spark_shockdetect:
    # Args: rdi=n, rsi=q, xmm0=tiny, rdx=shock
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r12

    movq    %rdi, %r13          # r13 = n
    movq    %rsi, %r14          # r14 = q
    movq    %rdx, %r15          # r15 = shock
    # tiny in xmm0

    xorq    %r12, %r12          # r12 = i
    testq   %r13, %r13
    jle     .Lexit

.Lloop:
    # i = r12
    # Compute base: q + 56*i for cell i-1's data start
    movq    %r12, %rax
    imull   $56, %eax
    leaq    (%r14, %rax, 1), %rbx    # rbx = q + 56*i

    # Load pressures: p[i-1] at 32(%rbx), p[i] at 88(%rbx), p[i+1] at 144(%rbx)
    movsd   32(%rbx),  %xmm1    # p[i-1]
    movsd   88(%rbx),  %xmm2    # p[i]
    movsd   144(%rbx), %xmm3    # p[i+1]

    # min_pressure = min(p[i-1], p[i], p[i+1])
    movsd   %xmm1, %xmm4
    minsd   %xmm2, %xmm4
    minsd   %xmm3, %xmm4        # xmm4 = min_pressure

    # Condition 1: |p[i+1] - p[i-1]| >= min_pressure
    movsd   %xmm3, %xmm5
    subsd   %xmm1, %xmm5        # xmm5 = p[i+1] - p[i-1]
    movdqa  .LC_mask(%rip), %xmm6
    andpd   %xmm5, %xmm6        # xmm6 = |p[i+1] - p[i-1]|

    # half_abs_diff = |p[i+1] - p[i-1]| / 2
    # 0.5 = 0x3FE0000000000000
    movsd   .LC_half(%rip), %xmm7
    mulsd   %xmm6, %xmm7        # xmm7 = |p[i+1] - p[i-1]| / 2

    # Check: half_abs_diff >= min_pressure
    cmpsd   %xmm4, %xmm7
    jb      .Lcond1_fail

    # Condition 2: (u[i+1] - u[i-1]) <= -0.2 * min_sound_speed
    # Load u[i-1] and u[i+1]
    movsd   8(%rbx),   %xmm1    # u[i-1]
    movsd   64(%rbx),  %xmm2    # u[i+1]
    subsd   %xmm1, %xmm2        # xmm2 = u[i+1] - u[i-1]

    # Compute sound speeds for i-1, i, i+1
    # Sound speed = sqrt(gamma * pressure / eff_density)
    # eff_density = (density < tiny) ? tiny : density

    # Cell i-1: density at 0(%rbx), gamma at 40(%rbx), pressure at 32(%rbx)
    movsd   0(%rbx), %xmm3
    cmpsd   %xmm0, %xmm3
    jnb     .Lden_ok_0
    movsd   %xmm0, %xmm3
.Lden_ok_0:
    movsd   40(%rbx), %xmm4
    movsd   32(%rbx), %xmm5
    mulsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    sqrtsd  %xmm4, %xmm4        # xmm4 = ss[i-1]

    # Cell i: density at 56(%rbx), gamma at 96(%rbx), pressure at 88(%rbx)
    movsd   56(%rbx), %xmm3
    cmpsd   %xmm0, %xmm3
    jnb     .Lden_ok_1
    movsd   %xmm0, %xmm3
.Lden_ok_1:
    movsd   96(%rbx), %xmm5
    movsd   88(%rbx), %xmm6
    mulsd   %xmm6, %xmm5
    divsd   %xmm3, %xmm5
    sqrtsd  %xmm5, %xmm5        # xmm5 = ss[i]

    # Cell i+1: density at 112(%rbx), gamma at 152(%rbx), pressure at 144(%rbx)
    movsd   112(%rbx), %xmm3
    cmpsd   %xmm0, %xmm3
    jnb     .Lden_ok_2
    movsd   %xmm0, %xmm3
.Lden_ok_2:
    movsd   152(%rbx), %xmm6
    movsd   144(%rbx), %xmm1
    mulsd   %xmm1, %xmm6
    divsd   %xmm3, %xmm6
    sqrtsd  %xmm6, %xmm6        # xmm6 = ss[i+1]

    # min_ss = min(ss[i-1], ss[i], ss[i+1])
    minsd   %xmm5, %xmm4        # xmm4 = min(ss[i-1], ss[i])
    minsd   %xmm6, %xmm4        # xmm4 = min_ss

    # threshold = -0.2 * min_ss
    # -0.2 = 0xBBCCCCCCCCCCCCCD
    movsd   .LC_neg02(%rip), %xmm5
    mulsd   %xmm4, %xmm5        # xmm5 = -0.2 * min_ss

    # Check: u_diff <= -0.2 * min_ss  i.e., xmm2 <= xmm5
    cmpsd   %xmm5, %xmm2
    ja      .Lcond2_fail        # if u_diff > -0.2*min_ss, condition 2 fails

    # Both conditions pass: shock[i] = 1
    movq    $1, (%r15, %r12, 8)
    jmp     .Lnext

.Lcond1_fail:
.Lcond2_fail:
    movq    $0, (%r15, %r12, 8)

.Lnext:
    incq    %r12
    cmpq    %r13, %r12
    jl      .Lloop

.Lexit:
    addq    $8*6, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .LC_mask:
    .quad   0x7FFFFFFFFFFFFFFF
    .quad   0x7FFFFFFFFFFFFFFF
    .LC_half:
    .long   0x00000000
    .long   0x3FE00000
    .LC_neg02:
    .long   0xCCCCCCCCCC
    .long   0xBBBCCCCD
    .section .text

    .section .note.GNU-stack, "", @progbits
