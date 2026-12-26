.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    xor %r8, %r8              # i = 0

    # Load constants
    movsd .Lconst_1e99(%rip), %xmm14   # 1e-99
    movsd .Lconst_085(%rip), %xmm15    # 0.85
    movsd .Lconst_010(%rip), %xmm13    # 0.10
    movsd .Lconst_075(%rip), %xmm12    # 0.75
    movsd .Lconst_050(%rip), %xmm11    # 0.50
    movsd .Lconst_1(%rip), %xmm10      # 1.0
    movsd .Lconst_0(%rip), %xmm9       # 0.0

    test %rdi, %rdi
    jz .Lend

.Lloop:
    # Compute base offset = 7*(i+2)
    mov %r8, %rax
    imul $7, %rax
    add $14, %rax

    # Load pressures
    movsd 144(%rsi,%rax,8), %xmm0     # PRES(i)  (4*8=32 bytes after cell start which is at 112 bytes)
    movsd 200(%rsi,%rax,8), %xmm1     # PRES(i+1)
    movsd 88(%rsi,%rax,8), %xmm2      # PRES(i-1)
    subsd %xmm2, %xmm1               # PRES(i+1) - PRES(i-1)
    movapd %xmm1, %xmm3
    andpd .Labs_mask(%rip), %xmm3    # dp = |PRES(i+1) - PRES(i-1)|
    movapd %xmm3, %xmm4

    # dp2 = |PRES(i+2) - PRES(i-2)|
    movsd 256(%rsi,%rax,8), %xmm2     # PRES(i+2)
    movsd 32(%rsi,%rax,8), %xmm5      # PRES(i-2)
    subsd %xmm5, %xmm2
    andpd .Labs_mask(%rip), %xmm2    # dp2

    # b = dp / max(dp2, 1e-99)
    movapd %xmm14, %xmm5
    maxsd %xmm2, %xmm5
    divsd %xmm5, %xmm4               # b

    # z = dp / (GAMC(i) * PRES(i))
    movsd 152(%rsi,%rax,8), %xmm5     # GAMC(i)
    mulsd %xmm0, %xmm5               # GAMC * PRES
    divsd %xmm5, %xmm3               # z

    # a = (0.85 - b) / 0.10
    movapd %xmm15, %xmm5
    subsd %xmm4, %xmm5
    divsd %xmm13, %xmm5
    minpd %xmm10, %xmm5              # clamp to 1.0 (min)
    maxpd %xmm9, %xmm5               # clamp to 0.0 (max)

    # f = 1.0
    movapd %xmm10, %xmm6

    # Check velocity condition
    movsd 120(%rsi,%rax,8), %xmm7     # VELX(i)
    movsd 176(%rsi,%rax,8), %xmm8     # VELX(i+1)

    comisd %xmm7, %xmm8
    jae .Lskip

    # Compute fz
    movapd %xmm12, %xmm0
    subsd %xmm3, %xmm0
    divsd %xmm11, %xmm0
    minpd %xmm10, %xmm0              # clamp to 1.0
    maxpd %xmm5, %xmm0               # max(a, fz)
    movapd %xmm0, %xmm6

.Lskip:
    minpd %xmm10, %xmm6
    movsd %xmm6, (%rdx,%r8,8)

    inc %r8
    cmp %rdi, %r8
    jl .Lloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size ni_flattening, .Lend - ni_flattening

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lconst_1e99:
    .double 1e-99
.Lconst_085:
    .double 0.85
.Lconst_010:
    .double 0.10
.Lconst_075:
    .double 0.75
.Lconst_050:
    .double 0.50
.Lconst_1:
    .double 1.0
.Lconst_0:
    .double 0.0
