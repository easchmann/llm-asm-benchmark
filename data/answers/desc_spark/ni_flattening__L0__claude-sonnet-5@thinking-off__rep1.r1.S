.intel_syntax noprefix
.text
.globl ni_flattening
.type ni_flattening,@function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    test rdi, rdi
    jle .Ldone

    xor rcx, rcx            # i = 0

    movsd xmm8, QWORD PTR .LC_1e99[rip]
    movsd xmm9, QWORD PTR .LC_085[rip]
    movsd xmm10, QWORD PTR .LC_010[rip]
    movsd xmm11, QWORD PTR .LC_1[rip]
    movsd xmm12, QWORD PTR .LC_0[rip]
    movsd xmm13, QWORD PTR .LC_075[rip]
    movsd xmm14, QWORD PTR .LC_050[rip]

.Lloop:
    # cell index base: (i+2)*7*8 bytes = (i+2)*56
    lea rax, [rcx + 2]      # i+2  -> index for cell i
    imul rax, rax, 56
    add rax, rsi            # pointer to cell i doubles

    # pointer to cell i+1
    lea r8, [rax + 56]
    # pointer to cell i-1
    lea r9, [rax - 56]
    # pointer to cell i+2
    lea r10, [rax + 112]
    # pointer to cell i-2
    lea r11, [rax - 112]

    # dp = PRES(i+1) - PRES(i-1), PRES offset = 4*8=32
    movsd xmm0, [r8 + 32]
    subsd xmm0, [r9 + 32]
    andpd xmm0, XMMWORD PTR .LC_ABS[rip]   # dp (abs)

    # dp2 = PRES(i+2) - PRES(i-2)
    movsd xmm1, [r10 + 32]
    subsd xmm1, [r11 + 32]
    andpd xmm1, XMMWORD PTR .LC_ABS[rip]   # dp2 (abs)

    # dp2clamp = max(dp2, 1e-99)
    movsd xmm2, xmm1
    maxsd xmm2, xmm8

    # b = dp / dp2clamp
    movsd xmm3, xmm0
    divsd xmm3, xmm2

    # z = dp / (GAMC(i) * PRES(i))  GAMC offset=5*8=40, PRES offset=32
    movsd xmm4, [rax + 40]
    mulsd xmm4, [rax + 32]
    movsd xmm5, xmm0
    divsd xmm5, xmm4

    # a = (0.85 - b) / 0.10
    movsd xmm6, xmm9
    subsd xmm6, xmm3
    divsd xmm6, xmm10
    minsd xmm6, xmm11
    maxsd xmm6, xmm12
    # xmm6 = a

    # f = 1.0 initially
    movsd xmm7, xmm11

    # compare VELX(i+1) < VELX(i); VELX offset = 1*8=8
    movsd xmm0, [r8 + 8]
    movsd xmm1, [rax + 8]
    comisd xmm0, xmm1
    jae .Lskip_f

    # fz = (0.75 - z) / 0.50
    movsd xmm2, xmm13
    subsd xmm2, xmm5
    divsd xmm2, xmm14
    minsd xmm2, xmm11
    # f = max(a, fz)
    movsd xmm7, xmm6
    maxsd xmm7, xmm2

.Lskip_f:
    minsd xmm7, xmm11
    movsd [rdx + rcx*8], xmm7

    inc rcx
    cmp rcx, rdi
    jl .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.LC_ABS:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
.LC_1e99:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_010:
    .double 0.10
.LC_1:
    .double 1.0
.LC_0:
    .double 0.0
.LC_075:
    .double 0.75
.LC_050:
    .double 0.50
