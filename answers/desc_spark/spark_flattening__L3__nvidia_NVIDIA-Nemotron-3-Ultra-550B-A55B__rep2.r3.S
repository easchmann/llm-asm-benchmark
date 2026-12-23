.section .rodata
.align 16
c_0p85:    .double 0.85
c_0p75:    .double 0.75
c_1e99:    .double 1e-99
c_1:       .double 1.0
c_10:      .double 10.0
c_2:       .double 2.0
abs_mask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
zero:      .quad 0, 0

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)
    # We use:
    #   rcx = i (loop index)
    #   r10 = base pointer for 7 cells (q + i*56)
    #   r9  = stack buffer pointer
    #   xmm8  = 0.85
    #   xmm9  = 0.75
    #   xmm12 = 1e-99
    #   xmm13 = 1.0
    #   xmm14 = 10.0
    #   xmm15 = 2.0
    #   xmm7  = min_val (running minimum for current i)

    # Prologue: allocate 264 bytes (16-byte aligned) and save callee-saved XMM registers
    sub $264, %rsp
    vmovapd %xmm8, 0(%rsp)
    vmovapd %xmm9, 16(%rsp)
    vmovapd %xmm10, 32(%rsp)
    vmovapd %xmm11, 48(%rsp)
    vmovapd %xmm12, 64(%rsp)
    vmovapd %xmm13, 80(%rsp)
    vmovapd %xmm14, 96(%rsp)
    vmovapd %xmm15, 112(%rsp)
    lea 128(%rsp), %r9          # r9 = buffer base (128 bytes, 16-byte aligned)

    # Load constants into xmm8-xmm15
    vmovsd c_0p85(%rip), %xmm8
    vmovsd c_0p75(%rip), %xmm9
    vmovsd c_1e99(%rip), %xmm12
    vmovsd c_1(%rip), %xmm13
    vmovsd c_10(%rip), %xmm14
    vmovsd c_2(%rip), %xmm15

    # Initialize loop variables
    mov %rsi, %r10         # r10 = q (base pointer for i=0)
    xor %rcx, %rcx         # i = 0

.Lloop:
    cmp %rdi, %rcx
    jge .Ldone

    # Initialize min_val = 1.0 for this i
    vmovapd %xmm13, %xmm7

    # Load 7 cells (i-3 .. i+3) into buffer.
    # Buffer layout:
    #   pressures[0..6] at 0(%r9) .. 48(%r9)
    #   xvels[0..4]   at 56(%r9) .. 88(%r9)
    #   gammas[0..2]  at 96(%r9) .. 112(%r9)

    # k=0: cell = r10 + 0
    vmovsd 32(%r10), %xmm0
    vmovsd %xmm0, 0(%r9)           # p[0]
    # k=1: cell = r10 + 56
    vmovsd 88(%r10), %xmm0
    vmovsd %xmm0, 8(%r9)           # p[1]
    vmovsd 64(%r10), %xmm0
    vmovsd %xmm0, 56(%r9)          # xv[0]
    # k=2: cell = r10 + 112
    vmovsd 144(%r10), %xmm0
    vmovsd %xmm0, 16(%r9)          # p[2]
    vmovsd 120(%r10), %xmm0
    vmovsd %xmm0, 64(%r9)          # xv[1]
    vmovsd 152(%r10), %xmm0
    vmovsd %xmm0, 96(%r9)          # g[0]
    # k=3: cell = r10 + 168
    vmovsd 200(%r10), %xmm0
    vmovsd %xmm0, 24(%r9)          # p[3]
    vmovsd 176(%r10), %xmm0
    vmovsd %xmm0, 72(%r9)          # xv[2]
    vmovsd 208(%r10), %xmm0
    vmovsd %xmm0, 104(%r9)         # g[1]
    # k=4: cell = r10 + 224
    vmovsd 256(%r10), %xmm0
    vmovsd %xmm0, 32(%r9)          # p[4]
    vmovsd 232(%r10), %xmm0
    vmovsd %xmm0, 80(%r9)          # xv[3]
    vmovsd 264(%r10), %xmm0
    vmovsd %xmm0, 112(%r9)         # g[2]
    # k=5: cell = r10 + 280
    vmovsd 312(%r10), %xmm0
    vmovsd %xmm0, 40(%r9)          # p[5]
    vmovsd 288(%r10), %xmm0
    vmovsd %xmm0, 88(%r9)          # xv[4]
    # k=6: cell = r10 + 336
    vmovsd 368(%r10), %xmm0
    vmovsd %xmm0, 48(%r9)          # p[6]

    # ---- Compute for j = i-1 (k=2) ----
    vmovsd 16(%r9), %xmm0   # p_j
    vmovsd 8(%r9), %xmm1    # p_jm1
    vmovsd 24(%r9), %xmm2   # p_jp1
    vmovsd 0(%r9), %xmm3    # p_jm2
    vmovsd 32(%r9), %xmm4   # p_jp2
    vmovsd 56(%r9), %xmm5   # u_jm1
    vmovsd 72(%r9), %xmm6   # u_jp1
    vmovsd 96(%r9), %xmm1   # gamma_j (reuse xmm1)

    # d = |p_jp1 - p_jm1|
    vsubsd %xmm1, %xmm2, %xmm2
    vandpd abs_mask(%rip), %xmm2, %xmm2
    # denom = |p_jp2 - p_jm2|
    vsubsd %xmm3, %xmm4, %xmm3
    vandpd abs_mask(%rip), %xmm3, %xmm3
    # denom = max(denom, 1e-99)
    vmaxsd %xmm12, %xmm3, %xmm3
    # beta = d / denom
    vdivsd %xmm3, %xmm2, %xmm2
    # z = d / (gamma_j * p_j)
    vmulsd %xmm0, %xmm1, %xmm1
    vdivsd %xmm1, %xmm2, %xmm1
    # term1 = (0.85 - beta) * 10
    vsubsd %xmm2, %xmm8, %xmm2
    vmulsd %xmm14, %xmm2, %xmm2
    # clamp term1 to [0,1]
    vmaxsd zero(%rip), %xmm2, %xmm2
    vminsd %xmm13, %xmm2, %xmm2
    # term2 = (0.75 - z) * 2
    vsubsd %xmm1, %xmm9, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    # term2 = min(term2, 1)
    vminsd %xmm13, %xmm1, %xmm1
    # val_true = max(term1, term2)
    vmaxsd %xmm1, %xmm2, %xmm2
    # condition: u_jp1 < u_jm1
    vcmpltpd %xmm5, %xmm6, %xmm3
    # blend: val = (mask & val_true) | (~mask & 1.0)
    vandpd %xmm3, %xmm2, %xmm2          # val_true & mask
    vandnpd %xmm3, %xmm13, %xmm0        # 1.0 & ~mask
    vorpd %xmm0, %xmm2, %xmm2           # blended value
    # min_val = min(min_val, val)
    vminsd %xmm2, %xmm7, %xmm7

    # ---- Compute for j = i (k=3) ----
    vmovsd 24(%r9), %xmm0   # p_j
    vmovsd 16(%r9), %xmm1   # p_jm1
    vmovsd 32(%r9), %xmm2   # p_jp1
    vmovsd 8(%r9), %xmm3    # p_jm2
    vmovsd 40(%r9), %xmm4   # p_jp2
    vmovsd 64(%r9), %xmm5   # u_jm1
    vmovsd 80(%r9), %xmm6   # u_jp1
    vmovsd 104(%r9), %xmm1  # gamma_j

    vsubsd %xmm1, %xmm2, %xmm2
    vandpd abs_mask(%rip), %xmm2, %xmm2
    vsubsd %xmm3, %xmm4, %xmm3
    vandpd abs_mask(%rip), %xmm3, %xmm3
    vmaxsd %xmm12, %xmm3, %xmm3
    vdivsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vdivsd %xmm1, %xmm2, %xmm1
    vsubsd %xmm2, %xmm8, %xmm2
    vmulsd %xmm14, %xmm2, %xmm2
    vmaxsd zero(%rip), %xmm2, %xmm2
    vminsd %xmm13, %xmm2, %xmm2
    vsubsd %xmm1, %xmm9, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vminsd %xmm13, %xmm1, %xmm1
    vmaxsd %xmm1, %xmm2, %xmm2
    vcmpltpd %xmm5, %xmm6, %xmm3
    vandpd %xmm3, %xmm2, %xmm2
    vandnpd %xmm3, %xmm13, %xmm0
    vorpd %xmm0, %xmm2, %xmm2
    vminsd %xmm2, %xmm7, %xmm7

    # ---- Compute for j = i+1 (k=4) ----
    vmovsd 32(%r9), %xmm0   # p_j
    vmovsd 24(%r9), %xmm1   # p_jm1
    vmovsd 40(%r9), %xmm2   # p_jp1
    vmovsd 16(%r9), %xmm3   # p_jm2
    vmovsd 48(%r9), %xmm4   # p_jp2
    vmovsd 72(%r9), %xmm5   # u_jm1
    vmovsd 88(%r9), %xmm6   # u_jp1
    vmovsd 112(%r9), %xmm1  # gamma_j

    vsubsd %xmm1, %xmm2, %xmm2
    vandpd abs_mask(%rip), %xmm2, %xmm2
    vsubsd %xmm3, %xmm4, %xmm3
    vandpd abs_mask(%rip), %xmm3, %xmm3
    vmaxsd %xmm12, %xmm3, %xmm3
    vdivsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm1, %xmm1
    vdivsd %xmm1, %xmm2, %xmm1
    vsubsd %xmm2, %xmm8, %xmm2
    vmulsd %xmm14, %xmm2, %xmm2
    vmaxsd zero(%rip), %xmm2, %xmm2
    vminsd %xmm13, %xmm2, %xmm2
    vsubsd %xmm1, %xmm9, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vminsd %xmm13, %xmm1, %xmm1
    vmaxsd %xmm1, %xmm2, %xmm2
    vcmpltpd %xmm5, %xmm6, %xmm3
    vandpd %xmm3, %xmm2, %xmm2
    vandnpd %xmm3, %xmm13, %xmm0
    vorpd %xmm0, %xmm2, %xmm2
    vminsd %xmm2, %xmm7, %xmm7

    # Store result
    vmovsd %xmm7, (%rdx, %rcx, 8)

    # Next iteration
    inc %rcx
    add $56, %r10
    jmp .Lloop

.Ldone:
    # Epilogue: restore callee-saved XMM registers
    vmovapd 0(%rsp), %xmm8
    vmovapd 16(%rsp), %xmm9
    vmovapd 32(%rsp), %xmm10
    vmovapd 48(%rsp), %xmm11
    vmovapd 64(%rsp), %xmm12
    vmovapd 80(%rsp), %xmm13
    vmovapd 96(%rsp), %xmm14
    vmovapd 112(%rsp), %xmm15
    add $264, %rsp
    ret

.size spark_flattening, .-spark_flattening
