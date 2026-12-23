.section .rodata
.align 16
.LC0_85:    .double 0.85
.LC0_75:    .double 0.75
.LC10_0:    .double 10.0
.LC2_0:     .double 2.0
.LC1e_99:   .double 1e-99
.LC1_0:     .double 1.0
.LC0_0:     .double 0.0

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    # Load constants into xmm8-xmm14
    vmovsd .LC0_85(%rip), %xmm8      # 0.85
    vmovsd .LC0_75(%rip), %xmm9      # 0.75
    vmovsd .LC10_0(%rip), %xmm10     # 10.0
    vmovsd .LC2_0(%rip), %xmm11      # 2.0
    vmovsd .LC1e_99(%rip), %xmm12    # 1e-99
    vmovsd .LC1_0(%rip), %xmm13      # 1.0
    vmovsd .LC0_0(%rip), %xmm14      # 0.0

    # Arguments: n in %rdi, q in %rsi, flat in %rdx
    mov %rdi, %rcx            # rcx = n (loop counter)
    mov %rsi, %r9             # r9 = base pointer (starts at q, cell -3)
    mov %rdx, %r10            # r10 = flat pointer

    test %rcx, %rcx
    jz .Lend

.Lloop_i:
    # Initialize m = 1.0
    vmovsd %xmm13, %xmm0

    # ----- Iteration 0: ii = i-1 (ii_rel = 2) -----
    vmovsd 32(%r9), %xmm1      # Pm2 (rel0)
    vmovsd 88(%r9), %xmm2      # Pm1 (rel1)
    vmovsd 144(%r9), %xmm3     # P   (rel2)
    vmovsd 200(%r9), %xmm4     # Pp1 (rel3)
    vmovsd 256(%r9), %xmm5     # Pp2 (rel4)
    vmovsd 64(%r9), %xmm6      # VELXm1 (rel1)
    vmovsd 176(%r9), %xmm7     # VELXp1 (rel3)
    vmovsd 152(%r9), %xmm15    # GAMC   (rel2)

    # Macro ITER 0
    vsubsd %xmm2, %xmm4, %xmm4      # dp = Pp1 - Pm1
    vabsd %xmm4, %xmm4              # ad = |dp|
    vmulsd %xmm3, %xmm15, %xmm2     # denom2 = GAMC * P
    vdivsd %xmm2, %xmm4, %xmm2      # z = ad / denom2
    vsubsd %xmm1, %xmm5, %xmm1      # dp2 = Pp2 - Pm2
    vabsd %xmm1, %xmm1              # ad2 = |dp2|
    vmaxsd %xmm12, %xmm1, %xmm1     # denom = max(ad2, 1e-99)
    vdivsd %xmm1, %xmm4, %xmm4      # beta = ad / denom
    vsubsd %xmm4, %xmm8, %xmm4      # 0.85 - beta
    vmulsd %xmm10, %xmm4, %xmm4     # f = (0.85 - beta) * 10.0
    vmaxsd %xmm14, %xmm4, %xmm4     # clamp low
    vminsd %xmm13, %xmm4, %xmm4     # clamp high
    vcomisd %xmm7, %xmm6            # compare VELXm1 and VELXp1 (xmm6 - xmm7)
    ja .Lthen_0
    vmovsd %xmm13, %xmm4            # f = 1.0
    jmp .Lendif_0
.Lthen_0:
    vsubsd %xmm2, %xmm9, %xmm2      # 0.75 - z
    vmulsd %xmm11, %xmm2, %xmm2     # fz = (0.75 - z) * 2.0
    vmaxsd %xmm14, %xmm2, %xmm2
    vminsd %xmm13, %xmm2, %xmm2
    vmaxsd %xmm2, %xmm4, %xmm4      # f = max(f, fz)
.Lendif_0:
    vminsd %xmm4, %xmm0, %xmm0      # m = min(m, f)

    # ----- Iteration 1: ii = i (ii_rel = 3) -----
    vmovsd 88(%r9), %xmm1       # Pm2 (rel1)
    vmovsd 144(%r9), %xmm2      # Pm1 (rel2)
    vmovsd 200(%r9), %xmm3      # P   (rel3)
    vmovsd 256(%r9), %xmm4      # Pp1 (rel4)
    vmovsd 312(%r9), %xmm5      # Pp2 (rel5)
    vmovsd 120(%r9), %xmm6      # VELXm1 (rel2)
    vmovsd 232(%r9), %xmm7      # VELXp1 (rel4)
    vmovsd 208(%r9), %xmm15     # GAMC   (rel3)

    # Macro ITER 1
    vsubsd %xmm2, %xmm4, %xmm4
    vabsd %xmm4, %xmm4
    vmulsd %xmm3, %xmm15, %xmm2
    vdivsd %xmm2, %xmm4, %xmm2
    vsubsd %xmm1, %xmm5, %xmm1
    vabsd %xmm1, %xmm1
    vmaxsd %xmm12, %xmm1, %xmm1
    vdivsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm4, %xmm8, %xmm4
    vmulsd %xmm10, %xmm4, %xmm4
    vmaxsd %xmm14, %xmm4, %xmm4
    vminsd %xmm13, %xmm4, %xmm4
    vcomisd %xmm7, %xmm6
    ja .Lthen_1
    vmovsd %xmm13, %xmm4
    jmp .Lendif_1
.Lthen_1:
    vsubsd %xmm2, %xmm9, %xmm2
    vmulsd %xmm11, %xmm2, %xmm2
    vmaxsd %xmm14, %xmm2, %xmm2
    vminsd %xmm13, %xmm2, %xmm2
    vmaxsd %xmm2, %xmm4, %xmm4
.Lendif_1:
    vminsd %xmm4, %xmm0, %xmm0

    # ----- Iteration 2: ii = i+1 (ii_rel = 4) -----
    vmovsd 144(%r9), %xmm1      # Pm2 (rel2)
    vmovsd 200(%r9), %xmm2      # Pm1 (rel3)
    vmovsd 256(%r9), %xmm3      # P   (rel4)
    vmovsd 312(%r9), %xmm4      # Pp1 (rel5)
    vmovsd 368(%r9), %xmm5      # Pp2 (rel6)
    vmovsd 176(%r9), %xmm6      # VELXm1 (rel3)
    vmovsd 288(%r9), %xmm7      # VELXp1 (rel5)
    vmovsd 264(%r9), %xmm15     # GAMC   (rel4)

    # Macro ITER 2
    vsubsd %xmm2, %xmm4, %xmm4
    vabsd %xmm4, %xmm4
    vmulsd %xmm3, %xmm15, %xmm2
    vdivsd %xmm2, %xmm4, %xmm2
    vsubsd %xmm1, %xmm5, %xmm1
    vabsd %xmm1, %xmm1
    vmaxsd %xmm12, %xmm1, %xmm1
    vdivsd %xmm1, %xmm4, %xmm4
    vsubsd %xmm4, %xmm8, %xmm4
    vmulsd %xmm10, %xmm4, %xmm4
    vmaxsd %xmm14, %xmm4, %xmm4
    vminsd %xmm13, %xmm4, %xmm4
    vcomisd %xmm7, %xmm6
    ja .Lthen_2
    vmovsd %xmm13, %xmm4
    jmp .Lendif_2
.Lthen_2:
    vsubsd %xmm2, %xmm9, %xmm2
    vmulsd %xmm11, %xmm2, %xmm2
    vmaxsd %xmm14, %xmm2, %xmm2
    vminsd %xmm13, %xmm2, %xmm2
    vmaxsd %xmm2, %xmm4, %xmm4
.Lendif_2:
    vminsd %xmm4, %xmm0, %xmm0

    # Store result
    vmovsd %xmm0, (%r10)

    # Advance pointers
    add $56, %r9        # next base (cell size = 7*8 = 56 bytes)
    add $8, %r10        # next flat element
    dec %rcx
    jnz .Lloop_i

.Lend:
    ret
.size spark_flattening, .-spark_flattening
