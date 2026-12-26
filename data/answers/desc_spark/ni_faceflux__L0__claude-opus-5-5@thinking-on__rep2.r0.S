    .section .rodata
    .align 16
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C_ONE:   .double 1.0
C_ZERO:  .double 0.0
C_HALF:  .double 0.5
C_1E99:  .double 1e-99
C_085:   .double 0.85
C_010:   .double 0.10
C_075:   .double 0.75
C_13_12: .quad 0x3FF1555555555555
C_025:   .double 0.25
C_3:     .double 3.0
C_4:     .double 4.0
C_5:     .double 5.0
C_6:     .double 6.0
C_7:     .double 7.0
C_11:    .double 11.0
C_1E36:  .double 1e-36
C_01:    .double 0.1
C_03:    .double 0.3
C_06:    .double 0.6

    .text

# cons+phys of state at \qo(%rsp) -> u at \uo(%rsp), f at \fo(%rsp)
.macro CONSPHYS qo, uo, fo
    movsd \qo+0(%rsp), %xmm8
    movsd \qo+8(%rsp), %xmm9
    movsd \qo+16(%rsp), %xmm10
    movsd \qo+24(%rsp), %xmm11
    movsd %xmm8, \uo+0(%rsp)
    movapd %xmm8, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, \uo+8(%rsp)
    movapd %xmm8, %xmm13
    mulsd %xmm10, %xmm13
    movsd %xmm13, \uo+16(%rsp)
    movapd %xmm8, %xmm14
    mulsd %xmm11, %xmm14
    movsd %xmm14, \uo+24(%rsp)
    movapd %xmm9, %xmm15
    mulsd %xmm9, %xmm15
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm15
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm15
    movsd C_HALF(%rip), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm15, %xmm10
    addsd \qo+48(%rsp), %xmm10
    movsd %xmm10, \uo+32(%rsp)
    mulsd %xmm9, %xmm8
    movsd %xmm8, \fo+0(%rsp)
    mulsd %xmm9, %xmm12
    addsd \qo+32(%rsp), %xmm12
    movsd %xmm12, \fo+8(%rsp)
    mulsd %xmm9, %xmm13
    movsd %xmm13, \fo+16(%rsp)
    mulsd %xmm9, %xmm14
    movsd %xmm14, \fo+24(%rsp)
    addsd \qo+32(%rsp), %xmm10
    mulsd %xmm9, %xmm10
    movsd %xmm10, \fo+32(%rsp)
.endm

# star state + flux; contact in xmm4, pstar in xmm5, F in r9
.macro STARFLUX qo, uo, fo, bnd
    movsd \qo+8(%rsp), %xmm8
    movapd \bnd, %xmm9
    subsd %xmm8, %xmm9
    movapd \bnd, %xmm10
    subsd %xmm4, %xmm10
    movsd \qo+0(%rsp), %xmm11
    mulsd %xmm9, %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm11, 384(%rsp)
    movapd %xmm11, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm12, 392(%rsp)
    movsd \uo+16(%rsp), %xmm12
    mulsd %xmm9, %xmm12
    divsd %xmm10, %xmm12
    movsd %xmm12, 400(%rsp)
    movsd \uo+24(%rsp), %xmm12
    mulsd %xmm9, %xmm12
    divsd %xmm10, %xmm12
    movsd %xmm12, 408(%rsp)
    movsd \uo+32(%rsp), %xmm12
    mulsd %xmm9, %xmm12
    movapd %xmm5, %xmm13
    mulsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    movsd \qo+32(%rsp), %xmm13
    mulsd %xmm8, %xmm13
    subsd %xmm13, %xmm12
    divsd %xmm10, %xmm12
    movsd %xmm12, 416(%rsp)

    movsd 384(%rsp), %xmm8
    subsd \uo+0(%rsp), %xmm8
    mulsd \bnd, %xmm8
    addsd \fo+0(%rsp), %xmm8
    movsd %xmm8, 0(%r9)
    movsd 392(%rsp), %xmm8
    subsd \uo+8(%rsp), %xmm8
    mulsd \bnd, %xmm8
    addsd \fo+8(%rsp), %xmm8
    movsd %xmm8, 8(%r9)
    movsd 400(%rsp), %xmm8
    subsd \uo+16(%rsp), %xmm8
    mulsd \bnd, %xmm8
    addsd \fo+16(%rsp), %xmm8
    movsd %xmm8, 16(%r9)
    movsd 408(%rsp), %xmm8
    subsd \uo+24(%rsp), %xmm8
    mulsd \bnd, %xmm8
    addsd \fo+24(%rsp), %xmm8
    movsd %xmm8, 24(%r9)
    movsd 416(%rsp), %xmm8
    subsd \uo+32(%rsp), %xmm8
    mulsd \bnd, %xmm8
    addsd \fo+32(%rsp), %xmm8
    movsd %xmm8, 32(%r9)
.endm

# conserved variables of cell at base register \b into registers
.macro CONSR b, r0, r1, r2, r3, r4, t
    movsd 0(\b), \r0
    movsd 8(\b), \r1
    mulsd \r0, \r1
    movsd 16(\b), \r2
    mulsd \r0, \r2
    movsd 24(\b), \r3
    mulsd \r0, \r3
    movsd 8(\b), \r4
    mulsd \r4, \r4
    movsd 16(\b), \t
    mulsd \t, \t
    addsd \t, \r4
    movsd 24(\b), \t
    mulsd \t, \t
    addsd \t, \r4
    movsd C_HALF(%rip), \t
    mulsd \r0, \t
    mulsd \r4, \t
    addsd 48(\b), \t
    movapd \t, \r4
.endm

    .globl ni_faceflux
    .type ni_faceflux, @function
ni_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $512, %rsp
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movsd %xmm0, 432(%rsp)
    movsd %xmm1, 440(%rsp)
    movsd %xmm2, 448(%rsp)
    movsd %xmm3, 456(%rsp)
    movq %r8, 464(%rsp)
    xorl %ebp, %ebp
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    jp 1f
    je 2f
1:  movl $1, %ebp
2:
    movq $-1, %rbx
    leaq 112(%r13), %r10

.Lcell:
    # ---- flattening ----
    movsd 88(%r10), %xmm0
    subsd -24(%r10), %xmm0
    andpd ABSMASK(%rip), %xmm0
    movsd 144(%r10), %xmm1
    subsd -80(%r10), %xmm1
    andpd ABSMASK(%rip), %xmm1
    maxsd C_1E99(%rip), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd 40(%r10), %xmm3
    mulsd 32(%r10), %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd C_085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd C_010(%rip), %xmm5
    minsd C_ONE(%rip), %xmm5
    maxsd C_ZERO(%rip), %xmm5
    movsd C_ONE(%rip), %xmm6
    movsd 8(%r10), %xmm7
    ucomisd 64(%r10), %xmm7
    jbe .Lnofz
    movsd C_075(%rip), %xmm8
    subsd %xmm4, %xmm8
    divsd C_HALF(%rip), %xmm8
    minsd C_ONE(%rip), %xmm8
    movapd %xmm5, %xmm6
    maxsd %xmm8, %xmm6
.Lnofz:
    minsd C_ONE(%rip), %xmm6
    movsd %xmm6, 472(%rsp)

    # ---- reconstruct ----
    xorl %eax, %eax
    movq %r10, %r11
.Lv:
    movsd -112(%r11), %xmm0
    movsd -56(%r11), %xmm1
    movsd (%r11), %xmm2
    movsd 56(%r11), %xmm3
    movsd 112(%r11), %xmm4
    # b1
    movapd %xmm1, %xmm8
    addsd %xmm1, %xmm8
    movapd %xmm0, %xmm5
    subsd %xmm8, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd C_13_12(%rip), %xmm5
    movapd %xmm1, %xmm8
    mulsd C_4(%rip), %xmm8
    movapd %xmm0, %xmm9
    subsd %xmm8, %xmm9
    movapd %xmm2, %xmm8
    mulsd C_3(%rip), %xmm8
    addsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9
    mulsd C_025(%rip), %xmm9
    addsd %xmm9, %xmm5
    # b2
    movapd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    movapd %xmm1, %xmm6
    subsd %xmm8, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd C_13_12(%rip), %xmm6
    movapd %xmm1, %xmm9
    subsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    mulsd C_025(%rip), %xmm9
    addsd %xmm9, %xmm6
    # b3
    movapd %xmm3, %xmm8
    addsd %xmm3, %xmm8
    movapd %xmm2, %xmm7
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd C_13_12(%rip), %xmm7
    movapd %xmm2, %xmm9
    mulsd C_3(%rip), %xmm9
    movapd %xmm3, %xmm8
    mulsd C_4(%rip), %xmm8
    subsd %xmm8, %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm9, %xmm9
    mulsd C_025(%rip), %xmm9
    addsd %xmm9, %xmm7
    # tau
    movapd %xmm5, %xmm10
    subsd %xmm7, %xmm10
    andpd ABSMASK(%rip), %xmm10
    addsd C_1E36(%rip), %xmm5
    movapd %xmm10, %xmm8
    divsd %xmm5, %xmm8
    addsd C_ONE(%rip), %xmm8
    movapd %xmm8, %xmm5
    addsd C_1E36(%rip), %xmm6
    movapd %xmm10, %xmm8
    divsd %xmm6, %xmm8
    addsd C_ONE(%rip), %xmm8
    movapd %xmm8, %xmm6
    addsd C_1E36(%rip), %xmm7
    movapd %xmm10, %xmm8
    divsd %xmm7, %xmm8
    addsd C_ONE(%rip), %xmm8
    movapd %xmm8, %xmm7
    # up weights
    movapd %xmm5, %xmm8
    mulsd C_01(%rip), %xmm8
    movapd %xmm6, %xmm9
    mulsd C_06(%rip), %xmm9
    movapd %xmm7, %xmm10
    mulsd C_03(%rip), %xmm10
    movapd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    divsd %xmm11, %xmm8
    divsd %xmm11, %xmm9
    divsd %xmm11, %xmm10
    # cp1
    movapd %xmm0, %xmm12
    addsd %xmm0, %xmm12
    movapd %xmm1, %xmm13
    mulsd C_7(%rip), %xmm13
    subsd %xmm13, %xmm12
    movapd %xmm2, %xmm13
    mulsd C_11(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd C_6(%rip), %xmm12
    mulsd %xmm12, %xmm8
    # cp2
    movapd %xmm2, %xmm12
    mulsd C_5(%rip), %xmm12
    subsd %xmm1, %xmm12
    movapd %xmm3, %xmm13
    addsd %xmm3, %xmm13
    addsd %xmm13, %xmm12
    divsd C_6(%rip), %xmm12
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm8
    # cp3
    movapd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    movapd %xmm3, %xmm13
    mulsd C_5(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm4, %xmm12
    divsd C_6(%rip), %xmm12
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm8
    movapd %xmm8, %xmm14
    # um weights
    movapd %xmm5, %xmm8
    mulsd C_03(%rip), %xmm8
    movapd %xmm6, %xmm9
    mulsd C_06(%rip), %xmm9
    movapd %xmm7, %xmm10
    mulsd C_01(%rip), %xmm10
    movapd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    divsd %xmm11, %xmm8
    divsd %xmm11, %xmm9
    divsd %xmm11, %xmm10
    # cm1
    movapd %xmm1, %xmm12
    mulsd C_5(%rip), %xmm12
    subsd %xmm0, %xmm12
    movapd %xmm2, %xmm13
    addsd %xmm2, %xmm13
    addsd %xmm13, %xmm12
    divsd C_6(%rip), %xmm12
    mulsd %xmm12, %xmm8
    # cm2
    movapd %xmm1, %xmm12
    addsd %xmm1, %xmm12
    movapd %xmm2, %xmm13
    mulsd C_5(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm3, %xmm12
    divsd C_6(%rip), %xmm12
    mulsd %xmm12, %xmm9
    addsd %xmm9, %xmm8
    # cm3
    movapd %xmm2, %xmm12
    mulsd C_11(%rip), %xmm12
    movapd %xmm3, %xmm13
    mulsd C_7(%rip), %xmm13
    subsd %xmm13, %xmm12
    movapd %xmm4, %xmm13
    addsd %xmm4, %xmm13
    addsd %xmm13, %xmm12
    divsd C_6(%rip), %xmm12
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm8
    movapd %xmm8, %xmm15
    # flatten blend
    movsd 472(%rsp), %xmm12
    mulsd %xmm12, %xmm15
    mulsd %xmm12, %xmm14
    movsd C_ONE(%rip), %xmm13
    subsd %xmm12, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm15
    addsd %xmm13, %xmm14
    # monotonicity check
    movapd %xmm14, %xmm8
    subsd %xmm2, %xmm8
    movapd %xmm2, %xmm9
    subsd %xmm15, %xmm9
    mulsd %xmm9, %xmm8
    xorpd %xmm9, %xmm9
    ucomisd %xmm8, %xmm9
    jb .Lkeep
    movapd %xmm2, %xmm14
    movapd %xmm2, %xmm15
.Lkeep:
    movsd %xmm15, 64(%rsp,%rax,8)
    movsd %xmm14, 128(%rsp,%rax,8)
    incq %rax
    addq $8, %r11
    cmpq $7, %rax
    jl .Lv

    movsd 440(%rsp), %xmm0
    movsd 448(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, 64(%rsp)
    movsd 96(%rsp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 96(%rsp)
    movsd 128(%rsp), %xmm2
    maxsd %xmm0, %xmm2
    movsd %xmm2, 128(%rsp)
    movsd 160(%rsp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, 160(%rsp)

    testq %rbx, %rbx
    js .Lcopy

    leaq (%rbx,%rbx,4), %r9
    shlq $3, %r9
    addq 464(%rsp), %r9

    xorl %ecx, %ecx
    testq %r15, %r15
    jz 3f
    cmpq $0, (%r14,%rbx,8)
    jne 4f
    cmpq $0, 8(%r14,%rbx,8)
    je 3f
4:  movl $1, %ecx
3:
    # ---- riemann ----
    movsd 0(%rsp), %xmm0
    minsd 64(%rsp), %xmm0
    minsd 32(%rsp), %xmm0
    minsd 96(%rsp), %xmm0
    movsd 432(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    ja .Lzero

    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd 104(%rsp), %xmm1
    mulsd 96(%rsp), %xmm1
    divsd 64(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd 8(%rsp), %xmm6
    subsd %xmm0, %xmm6
    movsd 72(%rsp), %xmm2
    subsd %xmm1, %xmm2
    minsd %xmm2, %xmm6
    movsd 8(%rsp), %xmm7
    addsd %xmm0, %xmm7
    movsd 72(%rsp), %xmm2
    addsd %xmm1, %xmm2
    maxsd %xmm2, %xmm7

    CONSPHYS 0, 192, 288
    CONSPHYS 64, 240, 336

    xorpd %xmm3, %xmm3
    testl %ecx, %ecx
    jz .Lhllc
    ucomisd %xmm3, %xmm6
    ja .LFL
    ucomisd %xmm7, %xmm3
    ja .LFR
    movapd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    movapd %xmm7, %xmm1
    mulsd %xmm6, %xmm1
.irp off,0,8,16,24,32
    movsd 288+\off(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    movsd 336+\off(%rsp), %xmm9
    mulsd %xmm6, %xmm9
    subsd %xmm9, %xmm8
    movsd 240+\off(%rsp), %xmm9
    subsd 192+\off(%rsp), %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm9, %xmm8
    divsd %xmm0, %xmm8
    movsd %xmm8, \off(%r9)
.endr
    jmp .Lvisc

.Lhllc:
    ucomisd %xmm3, %xmm6
    jae .LFL
    ucomisd %xmm7, %xmm3
    ja .LFR
    movapd %xmm6, %xmm0
    subsd 8(%rsp), %xmm0
    mulsd 0(%rsp), %xmm0
    movapd %xmm7, %xmm1
    subsd 72(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movapd %xmm1, %xmm4
    mulsd 72(%rsp), %xmm4
    movapd %xmm0, %xmm2
    mulsd 8(%rsp), %xmm2
    subsd %xmm2, %xmm4
    addsd 32(%rsp), %xmm4
    subsd 96(%rsp), %xmm4
    movapd %xmm1, %xmm2
    subsd %xmm0, %xmm2
    divsd %xmm2, %xmm4
    movapd %xmm4, %xmm5
    subsd 8(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    addsd 32(%rsp), %xmm5
    ucomisd %xmm3, %xmm4
    jae .LstarL
    STARFLUX 64, 240, 336, %xmm7
    jmp .Lvisc
.LstarL:
    STARFLUX 0, 192, 288, %xmm6
    jmp .Lvisc

.LFL:
.irp off,0,8,16,24,32
    movsd 288+\off(%rsp), %xmm8
    movsd %xmm8, \off(%r9)
.endr
    jmp .Lvisc
.LFR:
.irp off,0,8,16,24,32
    movsd 336+\off(%rsp), %xmm8
    movsd %xmm8, \off(%r9)
.endr
    jmp .Lvisc
.Lzero:
    xorpd %xmm8, %xmm8
.irp off,0,8,16,24,32
    movsd %xmm8, \off(%r9)
.endr

.Lvisc:
    testl %ebp, %ebp
    jz .Lcopy
    leaq -56(%r10), %r11
    movsd 8(%r11), %xmm0
    subsd 8(%r10), %xmm0
    maxsd C_ZERO(%rip), %xmm0
    mulsd 456(%rsp), %xmm0
    CONSR %r11, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm6
    CONSR %r10, %xmm7, %xmm8, %xmm9, %xmm10, %xmm11, %xmm12
    subsd %xmm7, %xmm1
    mulsd %xmm0, %xmm1
    addsd 0(%r9), %xmm1
    movsd %xmm1, 0(%r9)
    subsd %xmm8, %xmm2
    mulsd %xmm0, %xmm2
    addsd 8(%r9), %xmm2
    movsd %xmm2, 8(%r9)
    subsd %xmm9, %xmm3
    mulsd %xmm0, %xmm3
    addsd 16(%r9), %xmm3
    movsd %xmm3, 16(%r9)
    subsd %xmm10, %xmm4
    mulsd %xmm0, %xmm4
    addsd 24(%r9), %xmm4
    movsd %xmm4, 24(%r9)
    subsd %xmm11, %xmm5
    mulsd %xmm0, %xmm5
    addsd 32(%r9), %xmm5
    movsd %xmm5, 32(%r9)

.Lcopy:
    movups 128(%rsp), %xmm0
    movups %xmm0, 0(%rsp)
    movups 144(%rsp), %xmm0
    movups %xmm0, 16(%rsp)
    movups 160(%rsp), %xmm0
    movups %xmm0, 32(%rsp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)

    addq $56, %r10
    incq %rbx
    cmpq %r12, %rbx
    jle .Lcell

    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .note.GNU-stack,"",@progbits
