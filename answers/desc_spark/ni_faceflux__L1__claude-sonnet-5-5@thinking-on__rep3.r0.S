    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

    .equ O_F,  224
    .equ O_UL, 272
    .equ O_FL, 320
    .equ O_UR, 368
    .equ O_FR, 416

    # STATE: compute U and F of state stored at offset s(%rbx)
    .macro STATE s, U, F
    vmovsd \s(%rbx), %xmm0
    vmovsd \s+8(%rbx), %xmm1
    vmovsd \s+16(%rbx), %xmm2
    vmovsd \s+24(%rbx), %xmm3
    vmovsd \s+32(%rbx), %xmm4
    vmovsd \s+48(%rbx), %xmm5
    vmulsd %xmm0, %xmm1, %xmm6
    vmulsd %xmm0, %xmm2, %xmm7
    vmulsd %xmm0, %xmm3, %xmm8
    vmulsd %xmm1, %xmm1, %xmm9
    vmulsd %xmm2, %xmm2, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd %xmm3, %xmm3, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd .Lhalf(%rip), %xmm0, %xmm10
    vmulsd %xmm9, %xmm10, %xmm10
    vaddsd %xmm5, %xmm10, %xmm10
    vmovsd %xmm0, \U(%rbx)
    vmovsd %xmm6, \U+8(%rbx)
    vmovsd %xmm7, \U+16(%rbx)
    vmovsd %xmm8, \U+24(%rbx)
    vmovsd %xmm10, \U+32(%rbx)
    vmulsd %xmm1, %xmm0, %xmm11
    vmovsd %xmm11, \F(%rbx)
    vmulsd %xmm1, %xmm6, %xmm11
    vaddsd %xmm4, %xmm11, %xmm11
    vmovsd %xmm11, \F+8(%rbx)
    vmulsd %xmm1, %xmm7, %xmm11
    vmovsd %xmm11, \F+16(%rbx)
    vmulsd %xmm1, %xmm8, %xmm11
    vmovsd %xmm11, \F+24(%rbx)
    vaddsd %xmm4, %xmm10, %xmm11
    vmulsd %xmm1, %xmm11, %xmm11
    vmovsd %xmm11, \F+32(%rbx)
    .endm

    # CVEC: conserved vector of q cell at off(%r11) into dst(%rbx)
    .macro CVEC off, dst
    vmovsd \off(%r11), %xmm0
    vmovsd \off+8(%r11), %xmm1
    vmovsd \off+16(%r11), %xmm2
    vmovsd \off+24(%r11), %xmm3
    vmovsd \off+48(%r11), %xmm4
    vmulsd %xmm1, %xmm1, %xmm5
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm3, %xmm3, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd .Lhalf(%rip), %xmm0, %xmm6
    vmulsd %xmm5, %xmm6, %xmm6
    vaddsd %xmm4, %xmm6, %xmm6
    vmovsd %xmm6, \dst+32(%rbx)
    vmovsd %xmm0, \dst(%rbx)
    vmulsd %xmm1, %xmm0, %xmm1
    vmovsd %xmm1, \dst+8(%rbx)
    vmulsd %xmm2, %xmm0, %xmm2
    vmovsd %xmm2, \dst+16(%rbx)
    vmulsd %xmm3, %xmm0, %xmm3
    vmovsd %xmm3, \dst+24(%rbx)
    .endm

    .macro STARF i, reg
    vsubsd O_UL+\i(%rbx,%rdx), \reg, \reg
    vmulsd %xmm10, \reg, \reg
    vaddsd O_FL+\i(%rbx,%rdx), \reg, \reg
    vmovsd \reg, O_F+\i(%rbx)
    .endm

    .macro COPYF src
    vmovupd \src(%rbx), %ymm0
    vmovupd %ymm0, O_F(%rbx)
    vmovsd \src+32(%rbx), %xmm0
    vmovsd %xmm0, O_F+32(%rbx)
    .endm

ni_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $520, %rsp
    mov %rsp, %rbx
    mov %rdi, %r13
    mov %rsi, %r14
    mov %rdx, %r15
    mov %rcx, %r10
    mov %r8, %rbp
    vmovsd %xmm0, 192(%rbx)
    vmovsd %xmm1, 200(%rbx)
    vmovsd %xmm2, 208(%rbx)
    vmovsd %xmm3, 216(%rbx)

    lea 112(%r14), %rdi
    call .Lcell
    vmovups 128(%rbx), %ymm0
    vmovups %ymm0, (%rbx)
    vmovups 160(%rbx), %ymm0
    vmovups %ymm0, 32(%rbx)
    lea 168(%r14), %r11
    xor %r12d, %r12d

.Lface:
    mov %r11, %rdi
    call .Lcell
    vmovsd 0(%rbx), %xmm0
    vminsd 64(%rbx), %xmm0, %xmm0
    vmovsd 32(%rbx), %xmm1
    vminsd 96(%rbx), %xmm1, %xmm1
    vminsd %xmm1, %xmm0, %xmm0
    vmovsd 192(%rbx), %xmm1
    vucomisd %xmm0, %xmm1
    ja .Lzero

    STATE 0, O_UL, O_FL
    STATE 64, O_UR, O_FR

    vmovsd 40(%rbx), %xmm0
    vmulsd 32(%rbx), %xmm0, %xmm0
    vdivsd 0(%rbx), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd 104(%rbx), %xmm1
    vmulsd 96(%rbx), %xmm1, %xmm1
    vdivsd 64(%rbx), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd 8(%rbx), %xmm6
    vmovsd 72(%rbx), %xmm7
    vsubsd %xmm0, %xmm6, %xmm2
    vsubsd %xmm1, %xmm7, %xmm3
    vminsd %xmm3, %xmm2, %xmm14
    vaddsd %xmm0, %xmm6, %xmm4
    vaddsd %xmm1, %xmm7, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm15

    test %r10, %r10
    jz .Lnonhyb
    mov (%r15,%r12,8), %rax
    or 8(%r15,%r12,8), %rax
    jz .Lnonhyb
    vxorpd %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm14
    ja .LcopyFL
    vucomisd %xmm15, %xmm0
    ja .LcopyFR
    vsubsd %xmm14, %xmm15, %xmm12
    vmulsd %xmm14, %xmm15, %xmm13
    xor %eax, %eax
1:
    vmulsd O_FL(%rbx,%rax), %xmm15, %xmm0
    vmulsd O_FR(%rbx,%rax), %xmm14, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd O_UR(%rbx,%rax), %xmm2
    vsubsd O_UL(%rbx,%rax), %xmm2, %xmm2
    vmulsd %xmm2, %xmm13, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm12, %xmm0, %xmm0
    vmovsd %xmm0, O_F(%rbx,%rax)
    add $8, %rax
    cmp $40, %rax
    jb 1b
    jmp .Lvisc

.Lnonhyb:
    vxorpd %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm14
    jae .LcopyFL
    vucomisd %xmm15, %xmm0
    ja .LcopyFR
    vmovsd 0(%rbx), %xmm0
    vmovsd 8(%rbx), %xmm1
    vmovsd 32(%rbx), %xmm2
    vmovsd 64(%rbx), %xmm3
    vmovsd 72(%rbx), %xmm4
    vmovsd 96(%rbx), %xmm5
    vsubsd %xmm1, %xmm14, %xmm6
    vmulsd %xmm6, %xmm0, %xmm6
    vsubsd %xmm4, %xmm15, %xmm7
    vmulsd %xmm7, %xmm3, %xmm7
    vmulsd %xmm4, %xmm7, %xmm8
    vmulsd %xmm1, %xmm6, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vsubsd %xmm5, %xmm8, %xmm8
    vsubsd %xmm6, %xmm7, %xmm9
    vdivsd %xmm9, %xmm8, %xmm8
    vsubsd %xmm1, %xmm8, %xmm9
    vmulsd %xmm9, %xmm6, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vxorpd %xmm11, %xmm11, %xmm11
    vucomisd %xmm11, %xmm8
    jae 2f
    mov $64, %esi
    mov $96, %edx
    vmovapd %xmm15, %xmm10
    jmp 3f
2:
    xor %esi, %esi
    xor %edx, %edx
    vmovapd %xmm14, %xmm10
3:
    vmovsd (%rbx,%rsi), %xmm0
    vmovsd 8(%rbx,%rsi), %xmm1
    vmovsd 32(%rbx,%rsi), %xmm2
    vsubsd %xmm1, %xmm10, %xmm3
    vsubsd %xmm8, %xmm10, %xmm4
    vmulsd %xmm3, %xmm0, %xmm5
    vdivsd %xmm4, %xmm5, %xmm5
    vmulsd %xmm8, %xmm5, %xmm6
    vmulsd O_UL+16(%rbx,%rdx), %xmm3, %xmm7
    vdivsd %xmm4, %xmm7, %xmm7
    vmulsd O_UL+24(%rbx,%rdx), %xmm3, %xmm11
    vdivsd %xmm4, %xmm11, %xmm11
    vmulsd O_UL+32(%rbx,%rdx), %xmm3, %xmm12
    vmulsd %xmm8, %xmm9, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm1, %xmm2, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vdivsd %xmm4, %xmm12, %xmm12
    STARF 0, %xmm5
    STARF 8, %xmm6
    STARF 16, %xmm7
    STARF 24, %xmm11
    STARF 32, %xmm12
    jmp .Lvisc

.LcopyFL:
    COPYF O_FL
    jmp .Lvisc
.LcopyFR:
    COPYF O_FR
    jmp .Lvisc
.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, O_F(%rbx)
    vmovsd %xmm0, O_F+8(%rbx)
    vmovsd %xmm0, O_F+16(%rbx)
    vmovsd %xmm0, O_F+24(%rbx)
    vmovsd %xmm0, O_F+32(%rbx)

.Lvisc:
    vmovsd 216(%rbx), %xmm12
    vxorpd %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm12
    jbe .Lstore
    CVEC -56, O_UL
    CVEC 0, O_UR
    vmovsd -48(%r11), %xmm1
    vsubsd 8(%r11), %xmm1, %xmm1
    vxorpd %xmm0, %xmm0, %xmm0
    vmaxsd %xmm0, %xmm1, %xmm1
    vmulsd %xmm1, %xmm12, %xmm12
    xor %eax, %eax
4:
    vmovsd O_UL(%rbx,%rax), %xmm0
    vsubsd O_UR(%rbx,%rax), %xmm0, %xmm0
    vmulsd %xmm12, %xmm0, %xmm0
    vaddsd O_F(%rbx,%rax), %xmm0, %xmm0
    vmovsd %xmm0, O_F(%rbx,%rax)
    add $8, %rax
    cmp $40, %rax
    jb 4b

.Lstore:
    vmovupd O_F(%rbx), %ymm0
    vmovupd %ymm0, (%rbp)
    vmovsd O_F+32(%rbx), %xmm0
    vmovsd %xmm0, 32(%rbp)
    add $40, %rbp
    vmovups 128(%rbx), %ymm0
    vmovups %ymm0, (%rbx)
    vmovups 160(%rbx), %ymm0
    vmovups %ymm0, 32(%rbx)
    add $56, %r11
    inc %r12
    cmp %r13, %r12
    jbe .Lface

    vzeroupper
    add $520, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# ---------------------------------------------------------------
# cell routine: rdi = pointer to q of cell c; writes left at 64(%rbx),
# right at 128(%rbx). Clobbers rax, xmm0-15.
.Lcell:
    vmovsd 88(%rdi), %xmm0
    vsubsd -24(%rdi), %xmm0, %xmm0
    vandpd .Labsm(%rip), %xmm0, %xmm0
    vmovsd 144(%rdi), %xmm1
    vsubsd -80(%rdi), %xmm1, %xmm1
    vandpd .Labsm(%rip), %xmm1, %xmm1
    vmaxsd .Ltiny99(%rip), %xmm1, %xmm1
    vdivsd %xmm1, %xmm0, %xmm2
    vmovsd 40(%rdi), %xmm3
    vmulsd 32(%rdi), %xmm3, %xmm3
    vdivsd %xmm3, %xmm0, %xmm3
    vmovsd .L085(%rip), %xmm4
    vsubsd %xmm2, %xmm4, %xmm4
    vdivsd .L010(%rip), %xmm4, %xmm4
    vminsd .Lc1(%rip), %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4
    vmovsd .Lc1(%rip), %xmm15
    vmovsd 8(%rdi), %xmm6
    vucomisd 64(%rdi), %xmm6
    jbe 5f
    vmovsd .L075(%rip), %xmm6
    vsubsd %xmm3, %xmm6, %xmm6
    vdivsd .Lhalf(%rip), %xmm6, %xmm6
    vminsd .Lc1(%rip), %xmm6, %xmm6
    vmaxsd %xmm6, %xmm4, %xmm15
5:
    vminsd .Lc1(%rip), %xmm15, %xmm15

    xor %eax, %eax
.Lwk:
    vmovsd -112(%rdi,%rax), %xmm0
    vmovsd -56(%rdi,%rax), %xmm1
    vmovsd (%rdi,%rax), %xmm2
    vmovsd 56(%rdi,%rax), %xmm3
    vmovsd 112(%rdi,%rax), %xmm4
    # b1
    vmulsd .Lc2(%rip), %xmm1, %xmm11
    vsubsd %xmm11, %xmm0, %xmm12
    vaddsd %xmm2, %xmm12, %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vmulsd .Lc1312(%rip), %xmm12, %xmm12
    vmulsd .Lc4(%rip), %xmm1, %xmm13
    vsubsd %xmm13, %xmm0, %xmm14
    vmulsd .Lc3(%rip), %xmm2, %xmm11
    vaddsd %xmm11, %xmm14, %xmm14
    vmulsd %xmm14, %xmm14, %xmm14
    vmulsd .Lq(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm12, %xmm5
    # b2
    vmulsd .Lc2(%rip), %xmm2, %xmm11
    vsubsd %xmm11, %xmm1, %xmm12
    vaddsd %xmm3, %xmm12, %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vmulsd .Lc1312(%rip), %xmm12, %xmm12
    vsubsd %xmm3, %xmm1, %xmm14
    vmulsd %xmm14, %xmm14, %xmm14
    vmulsd .Lq(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm12, %xmm6
    # b3
    vmulsd .Lc2(%rip), %xmm3, %xmm11
    vsubsd %xmm11, %xmm2, %xmm12
    vaddsd %xmm4, %xmm12, %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vmulsd .Lc1312(%rip), %xmm12, %xmm12
    vmulsd .Lc3(%rip), %xmm2, %xmm13
    vmulsd .Lc4(%rip), %xmm3, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm4, %xmm13, %xmm13
    vmulsd %xmm13, %xmm13, %xmm13
    vmulsd .Lq(%rip), %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm7
    # tau
    vsubsd %xmm7, %xmm5, %xmm11
    vandpd .Labsm(%rip), %xmm11, %xmm11
    vmovsd .Leps(%rip), %xmm12
    vaddsd %xmm12, %xmm5, %xmm5
    vdivsd %xmm5, %xmm11, %xmm5
    vaddsd .Lc1(%rip), %xmm5, %xmm5
    vaddsd %xmm12, %xmm6, %xmm6
    vdivsd %xmm6, %xmm11, %xmm6
    vaddsd .Lc1(%rip), %xmm6, %xmm6
    vaddsd %xmm12, %xmm7, %xmm7
    vdivsd %xmm7, %xmm11, %xmm7
    vaddsd .Lc1(%rip), %xmm7, %xmm7
    # right weights
    vmulsd .Lw1(%rip), %xmm5, %xmm8
    vmulsd .Lw6(%rip), %xmm6, %xmm9
    vmulsd .Lw3(%rip), %xmm7, %xmm10
    vaddsd %xmm9, %xmm8, %xmm11
    vaddsd %xmm10, %xmm11, %xmm11
    vdivsd %xmm11, %xmm8, %xmm8
    vdivsd %xmm11, %xmm9, %xmm9
    vdivsd %xmm11, %xmm10, %xmm10
    # R1
    vmulsd .Lc2(%rip), %xmm0, %xmm12
    vmulsd .Lc7(%rip), %xmm1, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd .Lc11(%rip), %xmm2, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd .Lc6(%rip), %xmm12, %xmm12
    vmulsd %xmm8, %xmm12, %xmm14
    # R2
    vmulsd .Lc5(%rip), %xmm2, %xmm12
    vsubsd %xmm1, %xmm12, %xmm12
    vmulsd .Lc2(%rip), %xmm3, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd .Lc6(%rip), %xmm12, %xmm12
    vmulsd %xmm9, %xmm12, %xmm12
    vaddsd %xmm12, %xmm14, %xmm14
    # R3
    vmulsd .Lc2(%rip), %xmm2, %xmm12
    vmulsd .Lc5(%rip), %xmm3, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vsubsd %xmm4, %xmm12, %xmm12
    vdivsd .Lc6(%rip), %xmm12, %xmm12
    vmulsd %xmm10, %xmm12, %xmm12
    vaddsd %xmm12, %xmm14, %xmm14
    # left weights
    vmulsd .Lw3(%rip), %xmm5, %xmm8
    vmulsd .Lw6(%rip), %xmm6, %xmm9
    vmulsd .Lw1(%rip), %xmm7, %xmm10
    vaddsd %xmm9, %xmm8, %xmm11
    vaddsd %xmm10, %xmm11, %xmm11
    vdivsd %xmm11, %xmm8, %xmm8
    vdivsd %xmm11, %xmm9, %xmm9
    vdivsd %xmm11, %xmm10, %xmm10
    # L1
    vmulsd .Lc5(%rip), %xmm1, %xmm12
    vsubsd %xmm0, %xmm12, %xmm12
    vmulsd .Lc2(%rip), %xmm2, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd .Lc6(%rip), %xmm12, %xmm12
    vmulsd %xmm8, %xmm12, %xmm11
    # L2
    vmulsd .Lc2(%rip), %xmm1, %xmm12
    vmulsd .Lc5(%rip), %xmm2, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vsubsd %xmm3, %xmm12, %xmm12
    vdivsd .Lc6(%rip), %xmm12, %xmm12
    vmulsd %xmm9, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    # L3
    vmulsd .Lc11(%rip), %xmm2, %xmm12
    vmulsd .Lc7(%rip), %xmm3, %xmm13
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd .Lc2(%rip), %xmm4, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vdivsd .Lc6(%rip), %xmm12, %xmm12
    vmulsd %xmm10, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    # flattening blend
    vmovsd .Lc1(%rip), %xmm12
    vsubsd %xmm15, %xmm12, %xmm12
    vmulsd %xmm2, %xmm12, %xmm12
    vmulsd %xmm15, %xmm11, %xmm11
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm15, %xmm14, %xmm14
    vaddsd %xmm12, %xmm14, %xmm14
    vsubsd %xmm2, %xmm14, %xmm12
    vsubsd %xmm11, %xmm2, %xmm13
    vmulsd %xmm13, %xmm12, %xmm12
    vxorpd %xmm13, %xmm13, %xmm13
    vucomisd %xmm13, %xmm12
    ja 6f
    vmovapd %xmm2, %xmm11
    vmovapd %xmm2, %xmm14
6:
    vmovsd %xmm11, 64(%rbx,%rax)
    vmovsd %xmm14, 128(%rbx,%rax)
    add $8, %rax
    cmp $56, %rax
    jb .Lwk

    # floors
    vmovsd 64(%rbx), %xmm0
    vmaxsd 200(%rbx), %xmm0, %xmm0
    vmovsd %xmm0, 64(%rbx)
    vmovsd 96(%rbx), %xmm0
    vmaxsd 208(%rbx), %xmm0, %xmm0
    vmovsd %xmm0, 96(%rbx)
    vmovsd 128(%rbx), %xmm0
    vmaxsd 200(%rbx), %xmm0, %xmm0
    vmovsd %xmm0, 128(%rbx)
    vmovsd 160(%rbx), %xmm0
    vmaxsd 208(%rbx), %xmm0, %xmm0
    vmovsd %xmm0, 160(%rbx)
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .p2align 4
.Labsm:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc1:    .double 1.0
.Lc2:    .double 2.0
.Lc3:    .double 3.0
.Lc4:    .double 4.0
.Lc5:    .double 5.0
.Lc6:    .double 6.0
.Lc7:    .double 7.0
.Lc11:   .double 11.0
.Lc1312: .double 1.08333333333333333333
.Lq:     .double 0.25
.Lhalf:  .double 0.5
.Lw1:    .double 0.1
.Lw6:    .double 0.6
.Lw3:    .double 0.3
.Leps:   .double 1e-36
.Ltiny99: .double 1e-99
.L085:   .double 0.85
.L010:   .double 0.10
.L075:   .double 0.75

    .section .note.GNU-stack,"",@progbits
