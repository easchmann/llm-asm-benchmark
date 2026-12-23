.section .rodata
.align 16
C_1e_99: .double 1e-99
C_0p85:  .double 0.85
C_0p75:  .double 0.75
C_0p25:  .double 0.25
C_0p1:   .double 0.1
C_0p5:   .double 0.5
C_1:     .double 1.0
C_0:     .double 0.0

.section .text
.global spark_flattening
.type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Lend

    movq    %rdi, %rcx          # loop counter = n
    movq    %rsi, %r10          # base = q (points to cell -3)
    movq    %rdx, %r11          # flat_ptr = flat
    movsd   C_1(%rip), %xmm15   # m = 1.0 (will be reloaded each iteration)

.Lloop_i:
    # reset m = 1.0 for this i
    movsd   C_1(%rip), %xmm15

    # ---------- j = i-1 ----------
    # offsets from base (base = q + 56*i)
    movsd   32(%r10), %xmm0     # p[j-2] = p[i-3]
    movsd   88(%r10), %xmm1     # p[j-1] = p[i-2]
    movsd   144(%r10), %xmm2    # p[j]   = p[i-1]
    movsd   200(%r10), %xmm3    # p[j+1] = p[i]
    movsd   256(%r10), %xmm4    # p[j+2] = p[i+1]
    movsd   152(%r10), %xmm5    # gamma[j] = gamma[i-1]
    movsd   64(%r10), %xmm6     # u[j-1] = u[i-2]
    movsd   176(%r10), %xmm7    # u[j+1] = u[i]

    vsubsd  %xmm1, %xmm3, %xmm8     # d1 = p[j+1] - p[j-1]
    vabsd   %xmm8, %xmm8
    vsubsd  %xmm0, %xmm4, %xmm9     # d2 = p[j+2] - p[j-2]
    vabsd   %xmm9, %xmm9
    vmaxsd  C_1e_99(%rip), %xmm9, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm10    # beta = d1 / max(d2, 1e-99)
    vmulsd  %xmm2, %xmm5, %xmm11    # gamma[j] * p[j]
    vdivsd  %xmm11, %xmm8, %xmm11   # z = d1 / (gamma[j] * p[j])
    vsubsd  %xmm10, C_0p85(%rip), %xmm12  # 0.85 - beta
    vdivsd  C_0p1(%rip), %xmm12, %xmm12   # f = (0.85 - beta) / 0.1
    vminsd  C_1(%rip), %xmm12, %xmm12
    vmaxsd  C_0(%rip), %xmm12, %xmm12
    vucomisd %xmm6, %xmm7           # compare u[j+1] (xmm7) and u[j-1] (xmm6)
    jb      .Lthen_1
    movsd   C_1(%rip), %xmm12       # else f = 1
    jmp     .Ldone_1
.Lthen_1:
    vsubsd  %xmm11, C_0p75(%rip), %xmm13  # 0.75 - z
    vdivsd  C_0p5(%rip), %xmm13, %xmm13   # f2 = (0.75 - z) / 0.5
    vminsd  C_1(%rip), %xmm13, %xmm13
    vmaxsd  C_0(%rip), %xmm13, %xmm13
    vmaxsd  %xmm13, %xmm12, %xmm12        # f = max(f, f2)
.Ldone_1:
    vminsd  %xmm12, %xmm15, %xmm15        # m = min(m, f)

    # ---------- j = i ----------
    movsd   88(%r10), %xmm0     # p[j-2] = p[i-2]
    movsd   144(%r10), %xmm1    # p[j-1] = p[i-1]
    movsd   200(%r10), %xmm2    # p[j]   = p[i]
    movsd   256(%r10), %xmm3    # p[j+1] = p[i+1]
    movsd   312(%r10), %xmm4    # p[j+2] = p[i+2]
    movsd   208(%r10), %xmm5    # gamma[j] = gamma[i]
    movsd   120(%r10), %xmm6    # u[j-1] = u[i-1]
    movsd   232(%r10), %xmm7    # u[j+1] = u[i+1]

    vsubsd  %xmm1, %xmm3, %xmm8
    vabsd   %xmm8, %xmm8
    vsubsd  %xmm0, %xmm4, %xmm9
    vabsd   %xmm9, %xmm9
    vmaxsd  C_1e_99(%rip), %xmm9, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm10
    vmulsd  %xmm2, %xmm5, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vsubsd  %xmm10, C_0p85(%rip), %xmm12
    vdivsd  C_0p1(%rip), %xmm12, %xmm12
    vminsd  C_1(%rip), %xmm12, %xmm12
    vmaxsd  C_0(%rip), %xmm12, %xmm12
    vucomisd %xmm6, %xmm7
    jb      .Lthen_2
    movsd   C_1(%rip), %xmm12
    jmp     .Ldone_2
.Lthen_2:
    vsubsd  %xmm11, C_0p75(%rip), %xmm13
    vdivsd  C_0p5(%rip), %xmm13, %xmm13
    vminsd  C_1(%rip), %xmm13, %xmm13
    vmaxsd  C_0(%rip), %xmm13, %xmm13
    vmaxsd  %xmm13, %xmm12, %xmm12
.Ldone_2:
    vminsd  %xmm12, %xmm15, %xmm15

    # ---------- j = i+1 ----------
    movsd   144(%r10), %xmm0    # p[j-2] = p[i-1]
    movsd   200(%r10), %xmm1    # p[j-1] = p[i]
    movsd   256(%r10), %xmm2    # p[j]   = p[i+1]
    movsd   312(%r10), %xmm3    # p[j+1] = p[i+2]
    movsd   368(%r10), %xmm4    # p[j+2] = p[i+3]
    movsd   264(%r10), %xmm5    # gamma[j] = gamma[i+1]
    movsd   176(%r10), %xmm6    # u[j-1] = u[i]
    movsd   288(%r10), %xmm7    # u[j+1] = u[i+2]

    vsubsd  %xmm1, %xmm3, %xmm8
    vabsd   %xmm8, %xmm8
    vsubsd  %xmm0, %xmm4, %xmm9
    vabsd   %xmm9, %xmm9
    vmaxsd  C_1e_99(%rip), %xmm9, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm10
    vmulsd  %xmm2, %xmm5, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vsubsd  %xmm10, C_0p85(%rip), %xmm12
    vdivsd  C_0p1(%rip), %xmm12, %xmm12
    vminsd  C_1(%rip), %xmm12, %xmm12
    vmaxsd  C_0(%rip), %xmm12, %xmm12
    vucomisd %xmm6, %xmm7
    jb      .Lthen_3
    movsd   C_1(%rip), %xmm12
    jmp     .Ldone_3
.Lthen_3:
    vsubsd  %xmm11, C_0p75(%rip), %xmm13
    vdivsd  C_0p5(%rip), %xmm13, %xmm13
    vminsd  C_1(%rip), %xmm13, %xmm13
    vmaxsd  C_0(%rip), %xmm13, %xmm13
    vmaxsd  %xmm13, %xmm12, %xmm12
.Ldone_3:
    vminsd  %xmm12, %xmm15, %xmm15

    # store result
    movsd   %xmm15, (%r11)

    # advance pointers
    addq    $56, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lloop_i

.Lend:
    ret
