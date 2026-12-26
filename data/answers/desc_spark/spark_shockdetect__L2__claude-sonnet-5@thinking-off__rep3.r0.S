.text
.globl spark_shockdetect
.type spark_shockdetect,@function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   %xmm0, 8(%rsp)      # dummy, will be overwritten below if needed
    # We need tiny preserved across loop; keep it in xmm15 (callee doesn't need save for xmm)
    movsd   %xmm0, %xmm15       # xmm15 = tau

    xorq    %rcx, %rcx          # i = 0 loop counter

.Lloop:
    # cell index offset: cell i stored at q + 7*(i+1)*8 bytes = q + (i+1)*56
    # compute base pointers for i-1, i, i+1
    leaq    1(%rcx), %rax       # i+1 -> cell index for "i" in q layout (since q[7*(idx+1)+v], idx = i means offset (i+1)*56)
    # Actually let's define: ptr_i = q + (i+1)*56, ptr_im1 = q + i*56, ptr_ip1 = q + (i+2)*56
    movq    %rcx, %rax
    imulq   $56, %rax, %rax
    leaq    (%rsi,%rax), %r8     # r8 = q + i*56 = pointer to cell (i-1)
    addq    $56, %r8             # ? we'll fix below precisely
    # recompute cleanly:
    movq    %rcx, %rax
    imulq   $56, %rax, %r9       # r9 = i*56
    leaq    (%rsi,%r9), %r8      # r8 = &q[i-1]   (since idx=i-1 -> offset = i*56)
    leaq    56(%r8), %r10        # r10 = &q[i]    (offset = (i+1)*56)
    leaq    112(%r8), %r11       # r11 = &q[i+1]  (offset = (i+2)*56)

    # load fields
    # density offset 0, x-vel offset 8, pressure offset 32, gamma offset 40
    movsd   0(%r8), %xmm1        # rho_{i-1}
    movsd   0(%r10), %xmm2       # rho_i
    movsd   0(%r11), %xmm3       # rho_{i+1}

    movsd   8(%r8), %xmm4        # u_{i-1}
    movsd   8(%r11), %xmm5       # u_{i+1}

    movsd   32(%r8), %xmm6       # p_{i-1}
    movsd   32(%r10), %xmm7      # p_i
    movsd   32(%r11), %xmm8      # p_{i+1}

    movsd   40(%r8), %xmm9       # gamma_{i-1}
    movsd   40(%r10), %xmm10     # gamma_i
    movsd   40(%r11), %xmm11     # gamma_{i+1}

    # compute c_j = sqrt(gamma*p / max(rho, tau)) for j = i-1, i, i+1

    # c_{i-1}
    movapd  %xmm1, %xmm12
    maxsd   %xmm15, %xmm12       # max(rho_{i-1}, tau)
    mulsd   %xmm9, %xmm6_dummy_unused_placeholder
    # (placeholder removed below properly)

    jmp .Lcompute_cont

.Lcompute_cont:
    # redo properly using temp regs to avoid clobbering p values needed later
    # c_{i-1} = sqrt(gamma_{i-1}*p_{i-1} / max(rho_{i-1},tau))
    movapd  %xmm9, %xmm13
    mulsd   %xmm6, %xmm13        # gamma_{i-1}*p_{i-1}
    movapd  %xmm1, %xmm14
    maxsd   %xmm15, %xmm14       # max(rho_{i-1}, tau)
    divsd   %xmm14, %xmm13
    sqrtsd  %xmm13, %xmm13       # xmm13 = c_{i-1}

    # c_i
    movapd  %xmm10, %xmm0
    mulsd   %xmm7, %xmm0         # gamma_i*p_i
    movapd  %xmm2, %xmm14
    maxsd   %xmm15, %xmm14
    divsd   %xmm14, %xmm0
    sqrtsd  %xmm0, %xmm0         # xmm0 = c_i

    # c_{i+1}
    movapd  %xmm11, %xmm12
    mulsd   %xmm8, %xmm12        # gamma_{i+1}*p_{i+1}
    movapd  %xmm3, %xmm14
    maxsd   %xmm15, %xmm14
    divsd   %xmm14, %xmm12
    sqrtsd  %xmm12, %xmm12       # xmm12 = c_{i+1}

    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movapd  %xmm6, %xmm1         # reuse xmm1 for p_min (xmm1 rho_{i-1} no longer needed)
    minsd   %xmm7, %xmm1
    minsd   %xmm8, %xmm1         # xmm1 = p_min

    # c_min = min(c_{i-1}, c_i, c_{i+1})
    movapd  %xmm13, %xmm2        # reuse xmm2
    minsd   %xmm0, %xmm2
    minsd   %xmm12, %xmm2        # xmm2 = c_min

    # D_i = 0.5*(u_{i+1} - u_{i-1})
    subsd   %xmm4, %xmm5         # xmm5 = u_{i+1} - u_{i-1}
    mulsd   .Lhalf(%rip), %xmm5  # xmm5 = D_i

    # G_i = |0.5*(p_{i+1} - p_{i-1})|
    subsd   %xmm6, %xmm8         # xmm8 = p_{i+1} - p_{i-1}
    mulsd   .Lhalf(%rip), %xmm8
    andpd   .Labsmask(%rip), %xmm8   # xmm8 = G_i

    # threshold1 = 0.5 * p_min
    movapd  %xmm1, %xmm3
    mulsd   .Lhalf(%rip), %xmm3      # xmm3 = 0.5*p_min

    # threshold2 = -0.1 * c_min
    movapd  %xmm2, %xmm4
    mulsd   .Lneg_tenth(%rip), %xmm4 # xmm4 = -0.1*c_min

    # cond1: G_i >= 0.5*p_min  -> compare xmm8 >= xmm3
    comisd  %xmm3, %xmm8
    setae   %al
    movzbl  %al, %eax

    # cond2: D_i <= -0.1*c_min -> compare xmm5 <= xmm4
    comisd  %xmm5, %xmm4         # compares xmm4 (threshold) vs xmm5(D)? need D<=thresh
    # comisd sets flags based on xmm4 vs xmm5 comparison: result reflects xmm4 ? xmm5
    # we want D <= thresh  i.e. xmm5 <= xmm4
    # use comisd with operands reversed: comisd src, dst compares dst (op2) to src(op1)? 
    # Simplify: do comisd %xmm4, %xmm5  -> compares xmm5 (dest) to xmm4(src): sets flags as if dest - src
    comisd  %xmm4, %xmm5
    setbe   %bl
    movzbl  %bl, %ebx

    andl    %ebx, %eax           # eax = cond1 & cond2 (0 or 1)

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
