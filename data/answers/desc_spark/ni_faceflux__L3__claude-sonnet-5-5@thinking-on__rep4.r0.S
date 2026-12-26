    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

# Frame layout (offsets from %rsp)
#   0   prevR[7]   right-face state of the previous cell
#   56  curL[7]    left-face state of the current cell
#   112 curR[7]    right-face state of the current cell
#   168 tiny, 176 smalldens, 184 smallpres, 192 cvisc, 200 hybrid
#   208 UL[5], 248 UR[5], 288 FL[5], 328 FR[5]
#   368 SL candidate, 376 SR candidate, 384 SL, 392 SR

    .macro SIDE b, U, F
    vmovsd \b+0(%rsp), %xmm0
    vmovsd \b+8(%rsp), %xmm1
    vmovsd \b+16(%rsp), %xmm2
    vmovsd \b+24(%rsp), %xmm3
    vmovsd \b+32(%rsp), %xmm4
    vmovsd \b+40(%rsp), %xmm5
    vmovsd \b+48(%rsp), %xmm6
    vmulsd %xmm4, %xmm5, %xmm7
    vdivsd %xmm0, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm15
    vmulsd %xmm1, %xmm1, %xmm7
    vmulsd %xmm2, %xmm2, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm3, %xmm3, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd K05(%rip), %xmm0, %xmm8
    vmulsd %xmm7, %xmm8, %xmm8
    vaddsd %xmm6, %xmm8, %xmm8
    vmovsd %xmm0, \U+0(%rsp)
    vmulsd %xmm1, %xmm0, %xmm9
    vmovsd %xmm9, \U+8(%rsp)
    vmulsd %xmm2, %xmm0, %xmm10
    vmovsd %xmm10, \U+16(%rsp)
    vmulsd %xmm3, %xmm0, %xmm11
    vmovsd %xmm11, \U+24(%rsp)
    vmovsd %xmm8, \U+32(%rsp)
    vmovsd %xmm9, \F+0(%rsp)
    vmulsd %xmm1, %xmm9, %xmm12
    vaddsd %xmm4, %xmm12, %xmm12
    vmovsd %xmm12, \F+8(%rsp)
    vmulsd %xmm1, %xmm10, %xmm12
    vmovsd %xmm12, \F+16(%rsp)
    vmulsd %xmm1, %xmm11, %xmm12
    vmovsd %xmm12, \F+24(%rsp)
    vaddsd %xmm4, %xmm8, %xmm13
    vmulsd %xmm1, %xmm13, %xmm13
    vmovsd %xmm13, \F+32(%rsp)
    .endm

    .macro STAR b, U, F
    vmovsd \b+0(%rsp), %xmm0
    vmovsd \b+8(%rsp), %xmm1
    vmovsd \b+16(%rsp), %xmm2
    vmovsd \b+24(%rsp), %xmm6
    vmovsd \b+32(%rsp), %xmm7
    vmovsd \U+32(%rsp), %xmm10
    vsubsd %xmm1, %xmm5, %xmm11
    vsubsd %xmm3, %xmm5, %xmm12
    vmulsd %xmm11, %xmm0, %xmm13
    vdivsd %xmm12, %xmm13, %xmm13
    vmulsd %xmm11, %xmm10, %xmm14
    vmulsd %xmm3, %xmm4, %xmm9
    vaddsd %xmm9, %xmm14, %xmm14
    vmulsd %xmm1, %xmm7, %xmm9
    vsubsd %xmm9, %xmm14, %xmm14
    vdivsd %xmm12, %xmm14, %xmm14
    vsubsd \U+0(%rsp), %xmm13, %xmm9
    vmulsd %xmm5, %xmm9, %xmm9
    vaddsd \F+0(%rsp), %xmm9, %xmm9
    vmovsd %xmm9, 0(%r14)
    vmulsd %xmm3, %xmm13, %xmm9
    vsubsd \U+8(%rsp), %xmm9, %xmm9
    vmulsd %xmm5, %xmm9, %xmm9
    vaddsd \F+8(%rsp), %xmm9, %xmm9
    vmovsd %xmm9, 8(%r14)
    vmulsd %xmm2, %xmm13, %xmm9
    vsubsd \U+16(%rsp), %xmm9, %xmm9
    vmulsd %xmm5, %xmm9, %xmm9
    vaddsd \F+16(%rsp), %xmm9, %xmm9
    vmovsd %xmm9, 16(%r14)
    vmulsd %xmm6, %xmm13, %xmm9
    vsubsd \U+24(%rsp), %xmm9, %xmm9
    vmulsd %xmm5, %xmm9, %xmm9
    vaddsd \F+24(%rsp), %xmm9, %xmm9
    vmovsd %xmm9, 24(%r14)
    vsubsd \U+32(%rsp), %xmm14, %xmm9
    vmulsd %xmm5, %xmm9, %xmm9
    vaddsd \F+32(%rsp), %xmm9, %xmm9
    vmovsd %xmm9, 32(%r14)
    .endm

    .macro CONS o
    vmovsd \o+0(%rdi), %xmm3
    vmovsd \o+8(%rdi), %xmm4
    vmovsd \o+16(%rdi), %xmm5
    vmovsd \o+24(%rdi), %xmm6
    vmulsd %xmm4, %xmm4, %xmm8
    vmulsd %xmm5, %xmm5, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd %xmm6, %xmm6, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd %xmm3, %xmm8, %xmm8
    vmulsd K05(%rip), %xmm8, %xmm8
    vaddsd \o+48(%rdi), %xmm8, %xmm7
    vmulsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm3, %xmm5, %xmm5
    vmulsd %xmm3, %xmm6, %xmm6
    .endm

ni_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $408, %rsp
    vmovsd %xmm0, 168(%rsp)
    vmovsd %xmm1, 176(%rsp)
    vmovsd %xmm2, 184(%rsp)
    vmovsd %xmm3, 192(%rsp)
    movq %rcx, 200(%rsp)
    movq %rdi, %rbx
    movq %rsi, %rdi
    movq $-1, %r13
    movq %r8, %r14

.Lloop:
    # ---- flattening coefficient for cell c -> xmm15
    vmovsd 200(%rdi), %xmm0
    vsubsd 88(%rdi), %xmm0, %xmm0
    vandpd absmask(%rip), %xmm0, %xmm0
    vmovsd 256(%rdi), %xmm1
    vsubsd 32(%rdi), %xmm1, %xmm1
    vandpd absmask(%rip), %xmm1, %xmm1
    vmaxsd K1e99(%rip), %xmm1, %xmm1
    vdivsd %xmm1, %xmm0, %xmm1
    vmovsd 152(%rdi), %xmm2
    vmulsd 144(%rdi), %xmm2, %xmm2
    vdivsd %xmm2, %xmm0, %xmm2
    vmovsd K085(%rip), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vdivsd K010(%rip), %xmm3, %xmm3
    vxorpd %xmm4, %xmm4, %xmm4
    vmaxsd %xmm4, %xmm3, %xmm3
    vminsd K1(%rip), %xmm3, %xmm3
    vmovsd K075(%rip), %xmm5
    vsubsd %xmm2, %xmm5, %xmm5
    vdivsd K05(%rip), %xmm5, %xmm5
    vminsd K1(%rip), %xmm5, %xmm5
    vmaxsd %xmm5, %xmm3, %xmm3
    vminsd K1(%rip), %xmm3, %xmm3
    vmovsd 176(%rdi), %xmm6
    vmovsd 120(%rdi), %xmm7
    vcmpltsd %xmm7, %xmm6, %xmm6
    vmovsd K1(%rip), %xmm15
    vblendvpd %xmm6, %xmm3, %xmm15, %xmm15

    xorl %r11d, %r11d
.Lvar:
    vmovsd (%rdi,%r11), %xmm0
    vmovsd 56(%rdi,%r11), %xmm1
    vmovsd 112(%rdi,%r11), %xmm2
    vmovsd 168(%rdi,%r11), %xmm3
    vmovsd 224(%rdi,%r11), %xmm4
    # b1
    vaddsd %xmm1, %xmm1, %xmm5
    vaddsd %xmm5, %xmm5, %xmm6
    vsubsd %xmm5, %xmm0, %xmm7
    vaddsd %xmm2, %xmm7, %xmm7
    vsubsd %xmm6, %xmm0, %xmm8
    vaddsd %xmm2, %xmm2, %xmm9
    vaddsd %xmm2, %xmm9, %xmm10
    vaddsd %xmm10, %xmm8, %xmm8
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd K1312(%rip), %xmm7, %xmm7
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd K14(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm11
    # b2
    vsubsd %xmm9, %xmm1, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7
    vsubsd %xmm3, %xmm1, %xmm8
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd K1312(%rip), %xmm7, %xmm7
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd K14(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm12
    # b3
    vaddsd %xmm3, %xmm3, %xmm5
    vsubsd %xmm5, %xmm2, %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vaddsd %xmm5, %xmm5, %xmm6
    vsubsd %xmm6, %xmm10, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd K1312(%rip), %xmm7, %xmm7
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd K14(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm13
    # tau and c_k
    vsubsd %xmm13, %xmm11, %xmm14
    vandpd absmask(%rip), %xmm14, %xmm14
    vaddsd K1e36(%rip), %xmm11, %xmm5
    vdivsd %xmm5, %xmm14, %xmm5
    vaddsd K1(%rip), %xmm5, %xmm5
    vaddsd K1e36(%rip), %xmm12, %xmm6
    vdivsd %xmm6, %xmm14, %xmm6
    vaddsd K1(%rip), %xmm6, %xmm6
    vaddsd K1e36(%rip), %xmm13, %xmm7
    vdivsd %xmm7, %xmm14, %xmm7
    vaddsd K1(%rip), %xmm7, %xmm7
    # right-face value
    vmulsd K01(%rip), %xmm5, %xmm8
    vmulsd K06(%rip), %xmm6, %xmm9
    vmulsd K03(%rip), %xmm7, %xmm10
    vaddsd %xmm9, %xmm8, %xmm11
    vaddsd %xmm10, %xmm11, %xmm11
    vaddsd %xmm0, %xmm0, %xmm12
    vmulsd K7(%rip), %xmm1, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd K11(%rip), %xmm2, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd K6(%rip), %xmm12, %xmm12
    vmulsd %xmm8, %xmm12, %xmm12
    vmulsd K5(%rip), %xmm2, %xmm13
    vsubsd %xmm1, %xmm13, %xmm13
    vaddsd %xmm3, %xmm3, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vdivsd K6(%rip), %xmm13, %xmm13
    vmulsd %xmm9, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vaddsd %xmm2, %xmm2, %xmm13
    vmulsd K5(%rip), %xmm3, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vsubsd %xmm4, %xmm13, %xmm13
    vdivsd K6(%rip), %xmm13, %xmm13
    vmulsd %xmm10, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm11, %xmm12, %xmm12
    # left-face value
    vmulsd K03(%rip), %xmm5, %xmm8
    vmulsd K06(%rip), %xmm6, %xmm9
    vmulsd K01(%rip), %xmm7, %xmm10
    vaddsd %xmm9, %xmm8, %xmm11
    vaddsd %xmm10, %xmm11, %xmm11
    vmulsd K5(%rip), %xmm1, %xmm13
    vsubsd %xmm0, %xmm13, %xmm13
    vaddsd %xmm2, %xmm2, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vdivsd K6(%rip), %xmm13, %xmm13
    vmulsd %xmm8, %xmm13, %xmm5
    vaddsd %xmm1, %xmm1, %xmm13
    vmulsd K5(%rip), %xmm2, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vsubsd %xmm3, %xmm13, %xmm13
    vdivsd K6(%rip), %xmm13, %xmm13
    vmulsd %xmm9, %xmm13, %xmm13
    vaddsd %xmm13, %xmm5, %xmm5
    vmulsd K11(%rip), %xmm2, %xmm13
    vmulsd K7(%rip), %xmm3, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm4, %xmm4, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vdivsd K6(%rip), %xmm13, %xmm13
    vmulsd %xmm10, %xmm13, %xmm13
    vaddsd %xmm13, %xmm5, %xmm5
    vdivsd %xmm11, %xmm5, %xmm5
    # mix with cell value
    vmovsd K1(%rip), %xmm13
    vsubsd %xmm15, %xmm13, %xmm13
    vmulsd %xmm2, %xmm13, %xmm14
    vmulsd %xmm15, %xmm12, %xmm12
    vaddsd %xmm14, %xmm12, %xmm12
    vmulsd %xmm15, %xmm5, %xmm5
    vaddsd %xmm14, %xmm5, %xmm5
    vsubsd %xmm2, %xmm12, %xmm6
    vsubsd %xmm5, %xmm2, %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vxorpd %xmm7, %xmm7, %xmm7
    vcmpltsd %xmm6, %xmm7, %xmm7
    vblendvpd %xmm7, %xmm12, %xmm2, %xmm12
    vblendvpd %xmm7, %xmm5, %xmm2, %xmm5
    vmovsd %xmm5, 56(%rsp,%r11)
    vmovsd %xmm12, 112(%rsp,%r11)
    addq $8, %r11
    cmpq $56, %r11
    jb .Lvar

    # floors
    vmovsd 56(%rsp), %xmm0
    vmaxsd 176(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 56(%rsp)
    vmovsd 112(%rsp), %xmm0
    vmaxsd 176(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 112(%rsp)
    vmovsd 88(%rsp), %xmm0
    vmaxsd 184(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 88(%rsp)
    vmovsd 144(%rsp), %xmm0
    vmaxsd 184(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 144(%rsp)

    testq %r13, %r13
    js .Lcopy

    # ---- Riemann solver at face f = c; left = prevR (0), right = curL (56)
    vmovsd 0(%rsp), %xmm0
    vminsd 56(%rsp), %xmm0, %xmm0
    vminsd 32(%rsp), %xmm0, %xmm0
    vminsd 88(%rsp), %xmm0, %xmm0
    vmovsd 168(%rsp), %xmm1
    vucomisd %xmm1, %xmm0
    jb .Lzero

    SIDE 0, 208, 288
    vmovsd 8(%rsp), %xmm0
    vsubsd %xmm15, %xmm0, %xmm1
    vaddsd %xmm15, %xmm0, %xmm2
    vmovsd %xmm1, 368(%rsp)
    vmovsd %xmm2, 376(%rsp)
    SIDE 56, 248, 328
    vmovsd 64(%rsp), %xmm0
    vsubsd %xmm15, %xmm0, %xmm1
    vaddsd %xmm15, %xmm0, %xmm2
    vminsd 368(%rsp), %xmm1, %xmm1
    vmaxsd 376(%rsp), %xmm2, %xmm2
    vmovsd %xmm1, 384(%rsp)
    vmovsd %xmm2, 392(%rsp)
    vmovsd 384(%rsp), %xmm8
    vmovsd 392(%rsp), %xmm9
    vxorpd %xmm0, %xmm0, %xmm0

    cmpq $0, 200(%rsp)
    je .Lhllc
    movq (%rdx,%r13,8), %rax
    orq 8(%rdx,%r13,8), %rax
    jz .Lhllc
    # HLL
    vucomisd %xmm0, %xmm8
    ja .LcopyFL
    vucomisd %xmm0, %xmm9
    jb .LcopyFR
    vmulsd %xmm8, %xmm9, %xmm10
    vsubsd %xmm8, %xmm9, %xmm11
    xorl %eax, %eax
1:
    vmulsd 288(%rsp,%rax), %xmm9, %xmm1
    vmulsd 328(%rsp,%rax), %xmm8, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmovsd 248(%rsp,%rax), %xmm3
    vsubsd 208(%rsp,%rax), %xmm3, %xmm3
    vmulsd %xmm10, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    vdivsd %xmm11, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rax)
    addq $8, %rax
    cmpq $40, %rax
    jb 1b
    jmp .Lvisc

.Lhllc:
    vucomisd %xmm0, %xmm8
    jae .LcopyFL
    vucomisd %xmm0, %xmm9
    jb .LcopyFR
    vsubsd 8(%rsp), %xmm8, %xmm1
    vmulsd 0(%rsp), %xmm1, %xmm1
    vsubsd 64(%rsp), %xmm9, %xmm2
    vmulsd 56(%rsp), %xmm2, %xmm2
    vmulsd 64(%rsp), %xmm2, %xmm3
    vmulsd 8(%rsp), %xmm1, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3
    vaddsd 32(%rsp), %xmm3, %xmm3
    vsubsd 88(%rsp), %xmm3, %xmm3
    vsubsd %xmm1, %xmm2, %xmm4
    vdivsd %xmm4, %xmm3, %xmm3
    vsubsd 8(%rsp), %xmm3, %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vaddsd 32(%rsp), %xmm4, %xmm4
    vucomisd %xmm0, %xmm3
    jb .Lright
    vmovapd %xmm8, %xmm5
    STAR 0, 208, 288
    jmp .Lvisc
.Lright:
    vmovapd %xmm9, %xmm5
    STAR 56, 248, 328
    jmp .Lvisc

.LcopyFL:
    xorl %eax, %eax
2:
    movq 288(%rsp,%rax), %rcx
    movq %rcx, (%r14,%rax)
    addq $8, %rax
    cmpq $40, %rax
    jb 2b
    jmp .Lvisc

.LcopyFR:
    xorl %eax, %eax
3:
    movq 328(%rsp,%rax), %rcx
    movq %rcx, (%r14,%rax)
    addq $8, %rax
    cmpq $40, %rax
    jb 3b
    jmp .Lvisc

.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 0(%r14)
    vmovsd %xmm0, 8(%r14)
    vmovsd %xmm0, 16(%r14)
    vmovsd %xmm0, 24(%r14)
    vmovsd %xmm0, 32(%r14)

.Lvisc:
    vmovsd 192(%rsp), %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je .Lnovisc
    vmovsd 64(%rdi), %xmm2
    vsubsd 120(%rdi), %xmm2, %xmm2
    vmaxsd %xmm1, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    CONS 56
    vmovsd %xmm3, 208(%rsp)
    vmovsd %xmm4, 216(%rsp)
    vmovsd %xmm5, 224(%rsp)
    vmovsd %xmm6, 232(%rsp)
    vmovsd %xmm7, 240(%rsp)
    CONS 112
    vmovsd 208(%rsp), %xmm8
    vsubsd %xmm3, %xmm8, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8
    vaddsd 0(%r14), %xmm8, %xmm8
    vmovsd %xmm8, 0(%r14)
    vmovsd 216(%rsp), %xmm8
    vsubsd %xmm4, %xmm8, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8
    vaddsd 8(%r14), %xmm8, %xmm8
    vmovsd %xmm8, 8(%r14)
    vmovsd 224(%rsp), %xmm8
    vsubsd %xmm5, %xmm8, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8
    vaddsd 16(%r14), %xmm8, %xmm8
    vmovsd %xmm8, 16(%r14)
    vmovsd 232(%rsp), %xmm8
    vsubsd %xmm6, %xmm8, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8
    vaddsd 24(%r14), %xmm8, %xmm8
    vmovsd %xmm8, 24(%r14)
    vmovsd 240(%rsp), %xmm8
    vsubsd %xmm7, %xmm8, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8
    vaddsd 32(%r14), %xmm8, %xmm8
    vmovsd %xmm8, 32(%r14)
.Lnovisc:
    addq $40, %r14

.Lcopy:
    xorl %eax, %eax
4:
    movq 112(%rsp,%rax), %rcx
    movq %rcx, (%rsp,%rax)
    addq $8, %rax
    cmpq $56, %rax
    jb 4b
    addq $56, %rdi
    incq %r13
    cmpq %rbx, %r13
    jle .Lloop

    addq $408, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
K1:     .double 1.0
K05:    .double 0.5
K1e99:  .double 1e-99
K085:   .double 0.85
K010:   .double 0.10
K075:   .double 0.75
K1312:  .double 1.0833333333333333
K14:    .double 0.25
K1e36:  .double 1e-36
K7:     .double 7.0
K11:    .double 11.0
K5:     .double 5.0
K6:     .double 6.0
K01:    .double 0.1
K06:    .double 0.6
K03:    .double 0.3

    .section .note.GNU-stack,"",@progbits
