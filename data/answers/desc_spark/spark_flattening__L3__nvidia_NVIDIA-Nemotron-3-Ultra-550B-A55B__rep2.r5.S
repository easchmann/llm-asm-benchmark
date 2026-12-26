.section .rodata
.align 16
c_0p85:    .double 0.85
c_0p75:    .double 0.75
c_1e99:    .double 1e-99
c_1:       .double 1.0
c_0p1:     .double 0.1       # 0.85 - 0.75
c_0p5:     .double 0.5       # 0.75 - 0.25
abs_mask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.align 16
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)
    # Registers used:
    #   rcx = i (loop index)
    #   r10 = base pointer for cell i-3 (q + i*56)
    #   r9  = stack buffer pointer
    #   xmm8  = 0.85
    #   xmm9  = 0.75
    #   xmm10 = 1e-99
    #   xmm11 = 1.0
    #   xmm12 = 0.1
    #   xmm13 = 0.5
    #   xmm14 = min_val (running minimum for current i)
    #   xmm15 = abs_mask
    #   xmm0-xmm7 = temporaries

    # Prologue: allocate 272 bytes (16-byte aligned) and save callee-saved XMM registers
    sub $272, %rsp
    vmovapd %xmm8, 0(%rsp)
    vmovapd %xmm9, 16(%rsp)
    vmovapd %xmm10, 32(%rsp)
    vmovapd %xmm11, 48(%rsp)
    vmovapd %xmm12, 64(%rsp)
    vmovapd %xmm13, 80(%rsp)
    vmovapd %xmm14, 96(%rsp)
    vmovapd %xmm15, 112(%rsp)
    lea 128(%rsp), %r9          # r9 = buffer base (128 bytes, 16-byte aligned)

    # Load constants into xmm8-xmm13
    vmovsd c_0p85(%rip), %xmm8
    vmovsd c_0p75(%rip), %xmm9
    vmovsd c_1e99(%rip), %xmm10
    vmovsd c_1(%rip), %xmm11
    vmovsd c_0p1(%rip), %xmm12
    vmovsd c_0p5(%rip), %xmm13
    vmovapd abs_mask(%rip), %xmm15

    # Initialize loop variables
    mov %rsi, %r10         # r10 = q (base pointer for i=0)
    xor %rcx, %rcx         # i = 0

.Lloop:
    cmp %rdi, %rcx
    jge .Ldone

    # Initialize min_val = 1.0 for this i
    vmovapd %xmm11, %xmm14

    # Load 7 cells (i-3 .. i+3) into buffer.
    # Buffer layout:
    #   pressures[0..6] at 0(%r9) .. 48(%r9)          (7 doubles = 56 bytes)
    #   xvels[0..4]   at 56(%r9) .. 96(%r9)           (5 doubles = 40 bytes)
    #   gammas[0..2]  at 96(%r9) .. 112(%r9)          (3 doubles = 24 bytes)
    # Total 120 bytes, fits in 128 bytes.

    # k=0: cell = r10 + 0
    vmovsd 32(%r10), %xmm0
    vmovsd %xmm0, 0(%r9)            # p[0]
    # k=1: cell = r10 + 56
    vmovsd 88(%r10), %xmm0
    vmovsd %xmm0, 8(%r9)            # p[1]
    vmovsd 64(%r10), %xmm0
    vmovsd %xmm0, 56(%r9)           # xv[0]
    # k=2: cell = r10 + 112
    vmovsd 144(%r10), %xmm0
    vmovsd %xmm0, 16(%r9)           # p[2]
    vmovsd 120(%r10), %xmm0
    vmovsd %xmm0, 64(%r9)           # xv[1]
    vmovsd 152(%r10), %xmm0
    vmovsd %xmm0, 96(%r9)           # g[0]
    # k=3: cell = r10 + 168
    vmovsd 200(%r10), %xmm0
    vmovsd %xmm0, 24(%r9)           # p[3]
    vmovsd 176(%r10), %xmm0
    vmovsd %xmm0, 72(%r9)           # xv[2]
    vmovsd 208(%r10), %xmm0
    vmovsd %xmm0, 104(%r9)          # g[1]
    # k=4: cell = r10 + 224
    vmovsd 256(%r10), %xmm0
    vmovsd %xmm0, 32(%r9)           # p[4]
    vmovsd 232(%r10), %xmm0
    vmovsd %xmm0, 80(%r9)           # xv[3]
    vmovsd 264(%r10), %xmm0
    vmovsd %xmm0, 112(%r9)          # g[2]
    # k=5: cell = r10 + 280
    vmovsd 312(%r10), %xmm0
    vmovsd %xmm0, 40(%r9)           # p[5]
    vmovsd 288(%r10), %xmm0
    vmovsd %xmm0, 88(%r9)           # xv[4]
    # k=6: cell = r10 + 336
    vmovsd 368(%r10), %xmm0
    vmovsd %xmm0, 48(%r9)           # p[6]

    # ---- Compute for j = i-1 (k=2) ----
    vmovsd 16(%r9), %xmm0   # p_j
    vmovsd 8(%r9), %xmm1    # p_jm1
    vmovsd 24(%r9), %xmm2   # p_jp1
    vmovsd 0(%r9), %xmm3    # p_jm2
    vmovsd 32(%r9), %xmm4   # p_jp2
    vmovsd 64(%r9), %xmm5   # u_jm1
    vmovsd 80(%r9), %xmm6   # u_jp1
    vmovsd 96(%r9), %xmm7   # gamma_j

    # d = |p_jp1 - p_jm1|
    vsubsd %xmm1, %xmm2, %xmm1
    vandpd %xmm15, %xmm1, %xmm1
    # denom = |p_jp2 - p_jm2|
    vsubsd %xmm3, %xmm4, %xmm2
    vandpd %xmm15, %xmm2, %xmm2
    # denom = max(denom, 1e-99)
    vmaxsd %xmm10, %xmm2, %xmm2
    # beta = d / denom
    vdivsd %xmm2, %xmm1, %xmm2
    # z = d / (gamma_j * p_j)
    vmulsd %xmm0, %xmm7, %xmm3
    vdivsd %xmm3, %xmm1, %xmm3
    # compare u_jp1 < u_jm1
    vucomisd %xmm5, %xmm6
    jb .Lj1_below
    # not below: val = 1.0
    vmovapd %xmm11, %xmm1
    jmp .Lj1_done
.Lj1_below:
    # val1 = (0.85 - beta) / 0.1
    vsubsd %xmm2, %xmm8, %xmm4
    vdivsd %xmm12, %xmm4, %xmm4
    # clamp val1 to [0,1]
    vxorpd %xmm5, %xmm5, %xmm5   # 0.0
    vmaxsd %xmm5, %xmm4, %xmm4
    vminsd %xmm11, %xmm4, %xmm4
    # val2 = (0.75 - z) / 0.5
    vsubsd %xmm3, %xmm9, %xmm5
    vdivsd %xmm13, %xmm5, %xmm5
    # cap val2 at 1
    vminsd %xmm11, %xmm5, %xmm5
    # val = max(val1, val2)
    vmaxsd %xmm5, %xmm4, %xmm1
.Lj1_done:
    vminsd %xmm1, %xmm14, %xmm14   # min_val = min(min_val, val)

    # ---- Compute for j = i (k=3) ----
    vmovsd 24(%r9), %xmm0   # p_j
    vmovsd 16(%r9), %xmm1   # p_jm1
    vmovsd 32(%r9), %xmm2   # p_jp1
    vmovsd 8(%r9), %xmm3    # p_jm2
    vmovsd 40(%r9), %xmm4   # p_jp2
    vmovsd 72(%r9), %xmm5   # u_jm1
    vmovsd 88(%r9), %xmm6   # u_jp1
    vmovsd 104(%r9), %xmm7  # gamma_j

    vsubsd %xmm1, %xmm2, %xmm1
    vandpd %xmm15, %xmm1, %xmm1
    vsubsd %xmm3, %xmm4, %xmm2
    vandpd %xmm15, %xmm2, %xmm2
    vmaxsd %xmm10, %xmm2, %xmm2
    vdivsd %xmm2, %xmm1, %xmm2
    vmulsd %xmm0, %xmm7, %xmm3
    vdivsd %xmm3, %xmm1, %xmm3
    vucomisd %xmm5, %xmm6
    jb .Lj2_below
    vmovapd %xmm11, %xmm1
    jmp .Lj2_done
.Lj2_below:
    vsubsd %xmm2, %xmm8, %xmm4
    vdivsd %xmm12, %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4
    vminsd %xmm11, %xmm4, %xmm4
    vsubsd %xmm3, %xmm9, %xmm5
    vdivsd %xmm13, %xmm5, %xmm5
    vminsd %xmm11, %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm1
.Lj2_done:
    vminsd %xmm1, %xmm14, %xmm14

    # ---- Compute for j = i+1 (k=4) ----
    vmovsd 32(%r9), %xmm0   # p_j
    vmovsd 24(%r9), %xmm1   # p_jm1
    vmovsd 40(%r9), %xmm2   # p_jp1
    vmovsd 16(%r9), %xmm3   # p_jm2
    vmovsd 48(%r9), %xmm4   # p_jp2
    vmovsd 80(%r9), %xmm5   # u_jm1
    vmovsd 88(%r9), %xmm6   # u_jp1
    vmovsd 112(%r9), %xmm7  # gamma_j

    vsubsd %xmm1, %xmm2, %xmm1
    vandpd %xmm15, %xmm1, %xmm1
    vsubsd %xmm3, %xmm4, %xmm2
    vandpd %xmm15, %xmm2, %xmm2
    vmaxsd %xmm10, %xmm2, %xmm2
    vdivsd %xmm2, %xmm1, %xmm2
    vmulsd %xmm0, %xmm7, %xmm3
    vdivsd %xmm3, %xmm1, %xmm3
    vucomisd %xmm5, %xmm6
    jb .Lj3_below
    vmovapd %xmm11, %xmm1
    jmp .Lj3_done
.Lj3_below:
    vsubsd %xmm2, %xmm8, %xmm4
    vdivsd %xmm12, %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4
    vminsd %xmm11, %xmm4, %xmm4
    vsubsd %xmm3, %xmm9, %xmm5
    vdivsd %xmm13, %xmm5, %xmm5
    vminsd %xmm11, %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm1
.Lj3_done:
    vminsd %xmm1, %xmm14, %xmm14

    # Store result
    vmovsd %xmm14, (%rdx, %rcx, 8)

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
    add $272, %rsp
    ret

.size spark_flattening, .-spark_flattening
