/* call-id: 294741 */
.section .rodata
.align 8
const_half:
    .double 0.5
const_negtenth:
    .double -0.1
abs_mask:
    .quad 0x7fffffffffffffff

.section .text
.globl spark_shockdetect
.type spark_shockdetect,@function
spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, %xmm15            # keep tiny in xmm15
    movsd   const_half(%rip), %xmm13
    movsd   const_negtenth(%rip), %xmm14
    movq    abs_mask(%rip), %xmm12   # abs mask (low 64 bits), upper = 0

    movq    %rsi, %rcx
    addq    $56, %rcx                # rcx -> cell 0 record (q + 56*(0+1))
    movq    %rdx, %r8                # r8 = shock pointer
    movq    %rdi, %r9                # r9 = loop counter

.Lloop:
    # ---- pressure-jump condition ----
    movsd   88(%rcx), %xmm0          # p_{i+1}
    subsd   -24(%rcx), %xmm0         # p_{i+1} - p_{i-1}
    andpd   %xmm12, %xmm0            # |p_{i+1} - p_{i-1}|
    mulsd   %xmm13, %xmm0            # dp = 0.5*|...|

    movsd   -24(%rcx), %xmm1         # p_{i-1}
    minsd   32(%rcx), %xmm1          # min with p_i
    minsd   88(%rcx), %xmm1          # min with p_{i+1}
    mulsd   %xmm13, %xmm1            # 0.5*minp

    ucomisd %xmm1, %xmm0             # flags = dp vs 0.5*minp
    setae   %al                      # cond1 = (dp >= 0.5*minp)

    # ---- velocity-jump condition ----
    movsd   64(%rcx), %xmm2          # u_{i+1}
    subsd   -48(%rcx), %xmm2         # u_{i+1} - u_{i-1}
    mulsd   %xmm13, %xmm2            # du = 0.5*(u_{i+1}-u_{i-1})

    # sound speed, cell i-1
    movsd   -56(%rcx), %xmm3         # rho_{i-1}
    maxsd   %xmm15, %xmm3            # max(rho, tiny)
    movsd   -16(%rcx), %xmm4         # gamma_{i-1}
    mulsd   -24(%rcx), %xmm4         # gamma*p
    divsd   %xmm3, %xmm4             # gamma*p/rho_eff
    sqrtsd  %xmm4, %xmm4             # cs_{i-1}

    # sound speed, cell i
    movsd   0(%rcx), %xmm5           # rho_i
    maxsd   %xmm15, %xmm5
    movsd   40(%rcx), %xmm6          # gamma_i
    mulsd   32(%rcx), %xmm6          # gamma*p
    divsd   %xmm5, %xmm6
    sqrtsd  %xmm6, %xmm6             # cs_i

    # sound speed, cell i+1
    movsd   56(%rcx), %xmm7          # rho_{i+1}
    maxsd   %xmm15, %xmm7
    movsd   96(%rcx), %xmm8          # gamma_{i+1}
    mulsd   88(%rcx), %xmm8          # gamma*p
    divsd   %xmm7, %xmm8
    sqrtsd  %xmm8, %xmm8             # cs_{i+1}

    minsd   %xmm6, %xmm4             # min(cs_{i-1}, cs_i)
    minsd   %xmm8, %xmm4             # min(..., cs_{i+1}) = mincs

    mulsd   %xmm14, %xmm4            # threshold = -0.1 * mincs

    ucomisd %xmm4, %xmm2             # flags = du vs threshold
    setbe   %r11b                    # cond2 = (du <= threshold)  (use r11b, NOT rcx!)

    andb    %al, %r11b               # combine conditions
    movzbl  %r11b, %eax
    movq    %rax, (%r8)

    addq    $56, %rcx
    addq    $8, %r8
    decq    %r9
    jnz     .Lloop

.Ldone:
    ret

.size spark_shockdetect, .-spark_shockdetect
