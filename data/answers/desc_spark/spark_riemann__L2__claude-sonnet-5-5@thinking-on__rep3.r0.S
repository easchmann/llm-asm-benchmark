    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack scratch layout (bytes):
#   0   FL[5]    40  FR[5]    80  UL[5]    120  UR[5]
#   160 cL   168 cR   176 uL   184 uR

.macro STATE p, Foff, Uoff, coff
    vmovsd 0(\p), %xmm0
    vmovsd 8(\p), %xmm1
    vmovsd 16(\p), %xmm2
    vmovsd 24(\p), %xmm3
    vmovsd 32(\p), %xmm4
    vmulsd %xmm1, %xmm0, %xmm5          # rho*u
    vmovsd %xmm0, \Uoff(%rsp)
    vmovsd %xmm5, \Uoff+8(%rsp)
    vmulsd %xmm2, %xmm0, %xmm6
    vmovsd %xmm6, \Uoff+16(%rsp)
    vmulsd %xmm3, %xmm0, %xmm7
    vmovsd %xmm7, \Uoff+24(%rsp)
    vmovsd %xmm5, \Foff(%rsp)
    vmulsd %xmm1, %xmm5, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8
    vmovsd %xmm8, \Foff+8(%rsp)
    vmulsd %xmm2, %xmm5, %xmm8
    vmovsd %xmm8, \Foff+16(%rsp)
    vmulsd %xmm3, %xmm5, %xmm8
    vmovsd %xmm8, \Foff+24(%rsp)
    vmulsd %xmm1, %xmm1, %xmm8
    vmulsd %xmm2, %xmm2, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd %xmm3, %xmm3, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd %xmm0, %xmm8, %xmm8
    vmulsd %xmm12, %xmm8, %xmm8
    vaddsd 48(\p), %xmm8, %xmm9         # E
    vmovsd %xmm9, \Uoff+32(%rsp)
    vaddsd %xmm4, %xmm9, %xmm10
    vmulsd %xmm1, %xmm10, %xmm10
    vmovsd %xmm10, \Foff+32(%rsp)
    vmulsd 40(\p), %xmm4, %xmm10
    vdivsd %xmm0, %xmm10, %xmm10
    vsqrtsd %xmm10, %xmm10, %xmm10
    vmovsd %xmm10, \coff(%rsp)
    vmovsd %xmm1, \coff+16(%rsp)
.endm

.macro OUTK k, Foff, Uoff, S
    vsubsd \Uoff+8*\k(%rsp), %xmm9, %xmm8
    vmulsd \S, %xmm8, %xmm8
    vaddsd \Foff+8*\k(%rsp), %xmm8, %xmm8
    vmovsd %xmm8, 8*\k(%r9)
.endm

.macro STAR p, Foff, Uoff, S
    vmovsd 0(\p), %xmm0
    vmovsd 8(\p), %xmm1
    vmovsd 16(\p), %xmm2
    vmovsd 24(\p), %xmm3
    vmovsd 32(\p), %xmm4
    vsubsd %xmm1, \S, %xmm5             # N
    vsubsd %xmm10, \S, %xmm6            # D
    vmulsd %xmm5, %xmm0, %xmm7
    vdivsd %xmm6, %xmm7, %xmm7          # m
    vmovapd %xmm7, %xmm9
    OUTK 0, \Foff, \Uoff, \S
    vmulsd %xmm10, %xmm7, %xmm9
    OUTK 1, \Foff, \Uoff, \S
    vmulsd %xmm2, %xmm7, %xmm9
    OUTK 2, \Foff, \Uoff, \S
    vmulsd %xmm3, %xmm7, %xmm9
    OUTK 3, \Foff, \Uoff, \S
    vmulsd \Uoff+32(%rsp), %xmm5, %xmm9
    vmulsd %xmm10, %xmm11, %xmm8
    vaddsd %xmm8, %xmm9, %xmm9
    vmulsd %xmm1, %xmm4, %xmm8
    vsubsd %xmm8, %xmm9, %xmm9
    vdivsd %xmm6, %xmm9, %xmm9
    OUTK 4, \Foff, \Uoff, \S
.endm

.macro COPYF off
    vmovsd \off(%rsp), %xmm0
    vmovsd %xmm0, 0(%r9)
    vmovsd \off+8(%rsp), %xmm0
    vmovsd %xmm0, 8(%r9)
    vmovsd \off+16(%rsp), %xmm0
    vmovsd %xmm0, 16(%r9)
    vmovsd \off+24(%rsp), %xmm0
    vmovsd %xmm0, 24(%r9)
    vmovsd \off+32(%rsp), %xmm0
    vmovsd %xmm0, 32(%r9)
.endm

spark_riemann:
    subq $208, %rsp
    vmovapd %xmm0, %xmm13               # tiny
    movabsq $0x3fe0000000000000, %rax
    vmovq %rax, %xmm12                  # 0.5
    leaq 1(%rdi), %rdi                  # face count n+1
    leaq 56(%rsi), %rax                 # R ptr = qm cell 0
    movq %rdx, %rsi_dummy_fix
    .set rsi_dummy_fix, 0
    jmp .Lstart
.Lstart:
    # rdx = L ptr (qp), need R ptr in rsi
    movq %rax, %rsi
.Lloop:
    vmovsd 0(%rdx), %xmm0
    vucomisd %xmm0, %xmm13
    ja .Lzero
    vmovsd 32(%rdx), %xmm0
    vucomisd %xmm0, %xmm13
    ja .Lzero
    vmovsd 0(%rsi), %xmm0
    vucomisd %xmm0, %xmm13
    ja .Lzero
    vmovsd 32(%rsi), %xmm0
    vucomisd %xmm0, %xmm13
    ja .Lzero
    STATE %rdx, 0, 80, 160
    STATE %rsi, 40, 120, 168
    vmovsd 176(%rsp), %xmm0
    vmovsd 184(%rsp), %xmm1
    vmovsd 160(%rsp), %xmm2
    vmovsd 168(%rsp), %xmm3
    vsubsd %xmm2, %xmm0, %xmm4
    vsubsd %xmm3, %xmm1, %xmm5
    vminsd %xmm5, %xmm4, %xmm14         # SL
    vaddsd %xmm2, %xmm0, %xmm4
    vaddsd %xmm3, %xmm1, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm15         # SR
    testq %r8, %r8
    jz .Lhllc
    movq (%rcx), %rax
    orq 8(%rcx), %rax
    jz .Lhllc
    # HLLE
    vxorpd %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm14
    ja .LcopyL
    vucomisd %xmm15, %xmm0
    ja .LcopyR
    vmulsd %xmm14, %xmm15, %xmm4
    vsubsd %xmm14, %xmm15, %xmm5
    xorl %r10d, %r10d
.Lhl:
    vmovsd (%rsp,%r10), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd 40(%rsp,%r10), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 120(%rsp,%r10), %xmm2
    vsubsd 80(%rsp,%r10), %xmm2, %xmm2
    vmulsd %xmm4, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vdivsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lhl
    jmp .Lnext
.Lhllc:
    vxorpd %xmm9, %xmm9, %xmm9
    vucomisd %xmm9, %xmm14
    jae .LcopyL
    vmovsd 0(%rdx), %xmm0
    vmovsd 8(%rdx), %xmm1
    vmovsd 32(%rdx), %xmm2
    vsubsd %xmm1, %xmm14, %xmm3
    vmulsd %xmm3, %xmm0, %xmm3          # aL
    vmovsd 0(%rsi), %xmm4
    vmovsd 8(%rsi), %xmm5
    vmovsd 32(%rsi), %xmm6
    vsubsd %xmm5, %xmm15, %xmm7
    vmulsd %xmm7, %xmm4, %xmm7          # aR
    vmulsd %xmm5, %xmm7, %xmm8
    vmulsd %xmm1, %xmm3, %xmm0
    vsubsd %xmm0, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vsubsd %xmm6, %xmm8, %xmm8
    vsubsd %xmm3, %xmm7, %xmm0
    vdivsd %xmm0, %xmm8, %xmm10         # q*
    vsubsd %xmm1, %xmm10, %xmm11
    vmulsd %xmm3, %xmm11, %xmm11
    vaddsd %xmm2, %xmm11, %xmm11        # p*
    vucomisd %xmm9, %xmm10
    jae .LstarL
    vucomisd %xmm9, %xmm15
    jae .LstarR
    jmp .LcopyR
.LstarL:
    STAR %rdx, 0, 80, %xmm14
    jmp .Lnext
.LstarR:
    STAR %rsi, 40, 120, %xmm15
    jmp .Lnext
.LcopyL:
    COPYF 0
    jmp .Lnext
.LcopyR:
    COPYF 40
    jmp .Lnext
.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 0(%r9)
    vmovsd %xmm0, 8(%r9)
    vmovsd %xmm0, 16(%r9)
    vmovsd %xmm0, 24(%r9)
    vmovsd %xmm0, 32(%r9)
.Lnext:
    addq $56, %rdx
    addq $56, %rsi
    addq $8, %rcx
    addq $40, %r9
    decq %rdi
    jnz .Lloop
    addq $208, %rsp
    ret
    .size spark_riemann, .-spark_riemann
