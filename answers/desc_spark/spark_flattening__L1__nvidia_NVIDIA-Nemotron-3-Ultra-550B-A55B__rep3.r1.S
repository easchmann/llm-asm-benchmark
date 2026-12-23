.section .rodata
.align 16
C_1e_99:   .double 1e-99
C_0p85:    .double 0.85
C_0p75:    .double 0.75
C_0p25:    .double 0.25
C_0p1:     .double 0.1
C_0p5:     .double 0.5
C_1:       .double 1.0
C_0:       .double 0.0
.align 16
abs_mask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Lend

    # Load constants into xmm10-xmm15
    movsd   C_1e_99(%rip), %xmm10
    movsd   C_0p85(%rip), %xmm11
    movsd   C_0p75(%rip), %xmm12
    movsd   C_0p25(%rip), %xmm13
    movsd   C_0p1(%rip),  %xmm14
    movsd   C_0p5(%rip),  %xmm15

    movq    %rdi, %rcx          # loop counter = n
    movq    %rsi, %r10          # base = q (points to cell -3)
    movq    %rdx, %r11          # flat_ptr = flat

.Lloop_i:
    # m = 1.0
    movsd   C_1(%rip), %xmm9

    # ---------- j = i-1 ----------
    movsd   32(%r10), %xmm0     # p[j-2] = p[i-3]
    movsd   88(%r10), %xmm1     # p[j-1] = p[i-2]
    movsd   144(%r10), %xmm2    # p[j]   = p[i-1]
    movsd   200(%r10), %xmm3    # p[j+1] = p[i]
    movsd   256(%r10), %xmm4    # p[j+2] = p[i+1]
    movsd   152(%r10), %xmm5    # gamma[j] = gamma[i-1]
    movsd   64(%r10), %xmm6     # u[j-1] = u[i-2]
    movsd   176(%r10), %xmm7    # u[j+1] = u[i]

    vsubsd  %xmm0, %xmm4, %xmm0     # d2 = p[j+2] - p[j-2]
    vandpd  abs_mask(%rip), %xmm0, %xmm0
    vsubsd  %xmm1, %xmm3, %xmm1     # d1 = p[j+1] - p[j-1]
    vandpd  abs_mask(%rip), %xmm1, %xmm1
    vmulsd  %xmm2, %xmm5, %xmm3     # gamma[j] * p[j]
    vmaxsd  %xmm10, %xmm0, %xmm0    # max(d2, 1e-99)
    vdivsd  %xmm0, %xmm1, %xmm2     # beta = d1 / max(d2, 1e-99)
    vdivsd  %xmm3, %xmm1, %xmm3     # z = d1 / (gamma[j] * p[j])
    vsubsd  %xmm2, %xmm11, %xmm4    # 0.85 - beta
    vdivsd  %xmm14, %xmm4, %xmm4    # f = (0.85 - beta) / 0.1
    vminsd  C_1(%rip), %xmm4, %xmm4
    vmaxsd  C_0(%rip), %xmm4, %xmm4
    vucomisd %xmm6, %xmm7           # compare u[j+1] (xmm7) and u[j-1] (xmm6)
    jb      .Lthen_1
    movsd   C_1(%rip), %xmm4        # else f = 1
    jmp     .Ldone_1
.Lthen_1:
    vsubsd  %xmm3, %xmm12, %xmm5    # 0.75 - z
    vdivsd  %xmm15, %xmm5, %xmm5    # f2 = (0.75 - z) / 0.5
    vminsd  C_1(%rip), %xmm5, %xmm5
    vmaxsd  C_0(%rip), %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4     # f = max(f, f2)
.Ldone_1:
    vminsd  %xmm4, %xmm9, %xmm9     # m = min(m, f)

    # ---------- j = i ----------
    movsd   88(%r10), %xmm0     # p[j-2] = p[i-2]
    movsd   144(%r10), %xmm1    # p[j-1] = p[i-1]
    movsd   200(%r10), %xmm2    # p[j]   = p[i]
    movsd   256(%r10), %xmm3    # p[j+1] = p[i+1]
    movsd   312(%r10), %xmm4    # p[j+2] = p[i+2]
    movsd   208(%r10), %xmm5    # gamma[j] = gamma[i]
    movsd   120(%r10), %xmm6    # u[j-1] = u[i-1]
    movsd   232(%r10), %xmm7    # u[j+1] = u[i+1]

    vsubsd  %xmm0, %xmm4, %xmm0
    vandpd  abs_mask(%rip), %xmm0, %xmm0
    vsubsd  %xmm1, %xmm3, %xmm1
    vandpd  abs_mask(%rip), %xmm1, %xmm1
    vmulsd  %xmm2, %xmm5, %xmm3
    vmaxsd  %xmm10, %xmm0, %xmm0
    vdivsd  %xmm0, %xmm1, %xmm2
    vdivsd  %xmm3, %xmm1, %xmm3
    vsubsd  %xmm2, %xmm11, %xmm4
    vdivsd  %xmm14, %xmm4, %xmm4
    vminsd  C_1(%rip), %xmm4, %xmm4
    vmaxsd  C_0(%rip), %xmm4, %xmm4
    vucomisd %xmm6, %xmm7
    jb      .Lthen_2
    movsd   C_1(%rip), %xmm4
    jmp     .Ldone_2
.Lthen_2:
    vsubsd  %xmm3, %xmm12, %xmm5
    vdivsd  %xmm15, %xmm5, %xmm5
    vminsd  C_1(%rip), %xmm5, %xmm5
    vmaxsd  C_0(%rip), %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
.Ldone_2:
    vminsd  %xmm4, %xmm9, %xmm9

    # ---------- j = i+1 ----------
    movsd   144(%r10), %xmm0    # p[j-2] = p[i-1]
    movsd   200(%r10), %xmm1    # p[j-1] = p[i]
    movsd   256(%r10), %xmm2    # p[j]   = p[i+1]
    movsd   312(%r10), %xmm3    # p[j+1] = p[i+2]
    movsd   368(%r10), %xmm4    # p[j+2] = p[i+3]
    movsd   264(%r10), %xmm5    # gamma[j] = gamma[i+1]
    movsd   176(%r10), %xmm6    # u[j-1] = u[i]
    movsd   288(%r10), %xmm7    # u[j+1] = u[i+2]

    vsubsd  %xmm0, %xmm4, %xmm0
    vandpd  abs_mask(%rip), %xmm0, %xmm0
    vsubsd  %xmm1, %xmm3, %xmm1
    vandpd  abs_mask(%rip), %xmm1, %xmm1
    vmulsd  %xmm2, %xmm5, %xmm3
    vmaxsd  %xmm10, %xmm0, %xmm0
    vdivsd  %xmm0, %xmm1, %xmm2
    vdivsd  %xmm3, %xmm1, %xmm3
    vsubsd  %xmm2, %xmm11, %xmm4
    vdivsd  %xmm14, %xmm4, %xmm4
    vminsd  C_1(%rip), %xmm4, %xmm4
    vmaxsd  C_0(%rip), %xmm4, %xmm4
    vucomisd %xmm6, %xmm7
    jb      .Lthen_3
    movsd   C_1(%rip), %xmm4
    jmp     .Ldone_3
.Lthen_3:
    vsubsd  %xmm3, %xmm12, %xmm5
    vdivsd  %xmm15, %xmm5, %xmm5
    vminsd  C_1(%rip), %xmm5, %xmm5
    vmaxsd  C_0(%rip), %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
.Ldone_3:
    vminsd  %xmm4, %xmm9, %xmm9

    # store result
    movsd   %xmm9, (%r11)

    # advance pointers
    addq    $56, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lloop_i

.Lend:
    ret

.size spark_flattening, .-spark_flattening
