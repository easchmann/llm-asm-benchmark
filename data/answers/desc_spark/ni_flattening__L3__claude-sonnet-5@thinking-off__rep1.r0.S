.text
.globl ni_flattening
.type ni_flattening,@function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # i = 0
    movsd   .Lc_1em99(%rip), %xmm8
    movsd   .Lc_085(%rip), %xmm9
    movsd   .Lc_010(%rip), %xmm10
    movsd   .Lc_075(%rip), %xmm11
    movsd   .Lc_050(%rip), %xmm12
    movsd   .Lc_1(%rip), %xmm13
    movsd   .Lc_0(%rip), %xmm14

.Lloop:
    # cell index base: (i+2) -> row offset = 7*(i+2)*8 bytes
    # compute addresses for cells i-2..i+2
    movq    %rcx, %rax
    addq    $2, %rax            # i+2
    imulq   $56, %rax, %r8      # offset of cell i (row i+2) in bytes = 56*(i+2)
    # row for cell k = i + off : base_offset = 56*(i+2+off)
    # We'll compute each needed row address directly.

    leaq    (%rsi, %r8), %r9    # r9 = &q[cell i]      (pressure at +32, xvel at +8)

    movq    %r8, %r10
    subq    $112, %r10          # cell i-2 : -2*56
    leaq    (%rsi, %r10), %r10  # &q[cell i-2]

    movq    %r8, %r11
    subq    $56, %r11           # cell i-1
    leaq    (%rsi, %r11), %r11

    movq    %r8, %r12
    addq    $56, %r12           # cell i+1
    leaq    (%rsi, %r12), %r12

    movq    %r8, %r13
    addq    $112, %r13          # cell i+2
    leaq    (%rsi, %r13), %r13

    # pressures: offset +32 within a cell (density0,xv8,yv16,zv24,press32,gamma40,eint48)
    movsd   32(%r11), %xmm0      # p(i-1)
    movsd   32(%r12), %xmm1      # p(i+1)
    movsd   32(%r10), %xmm2      # p(i-2)
    movsd   32(%r13), %xmm3      # p(i+2)
    movsd   32(%r9), %xmm4       # p(i)
    movsd   40(%r9), %xmm5       # gamma(i)

    # d = |p(i+1) - p(i-1)|
    movapd  %xmm1, %xmm6
    subsd   %xmm0, %xmm6
    andpd   .Labsmask(%rip), %xmm6   # xmm6 = d

    # denom = |p(i+2) - p(i-2)|, clamp to >=1e-99
    movapd  %xmm3, %xmm7
    subsd   %xmm2, %xmm7
    andpd   .Labsmask(%rip), %xmm7
    maxsd   %xmm8, %xmm7             # xmm7 = max(denom, 1e-99)

    # b = d / denom
    movapd  %xmm6, %xmm0
    divsd   %xmm7, %xmm0             # xmm0 = b

    # z = d / (gamma * p(i))
    movapd  %xmm5, %xmm1
    mulsd   %xmm4, %xmm1              # gamma*p(i)
    movapd  %xmm6, %xmm2
    divsd   %xmm1, %xmm2              # xmm2 = z

    # xvel(i+1) < xvel(i) ?
    movsd   8(%r12), %xmm3            # xvel(i+1)
    movsd   8(%r9), %xmm4             # xvel(i)
    comisd  %xmm4, %xmm3              # compare xvel(i+1) vs xvel(i)
    jae     .Lelseone

    # term1 = clamp((0.85 - b)/0.10, 0, 1)
    movapd  %xmm9, %xmm5     # 0.85
    subsd   %xmm0, %xmm5     # 0.85 - b
    divsd   %xmm10, %xmm5    # /0.10
    maxsd   %xmm14, %xmm5    # max with 0
    minsd   %xmm13, %xmm5    # min with 1

    # term2 = min((0.75 - z)/0.50, 1)
    movapd  %xmm11, %xmm6    # 0.75
    subsd   %xmm2, %xmm6     # 0.75 - z
    divsd   %xmm12, %xmm6    # /0.50
    minsd   %xmm13, %xmm6    # min with 1

    maxsd   %xmm6, %xmm5     # larger of term1, term2
    minsd   %xmm13, %xmm5    # cap at 1
    movsd   %xmm5, (%rdx, %rcx, 8)
    jmp     .Lnext

.Lelseone:
    movsd   %xmm13, (%rdx, %rcx, 8)

.Lnext:
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.size ni_flattening, .-ni_flattening

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
.Lc_1em99:
    .double 1e-99
.Lc_085:
    .double 0.85
.Lc_010:
    .double 0.10
.Lc_075:
    .double 0.75
.Lc_050:
    .double 0.50
.Lc_1:
    .double 1.0
.Lc_0:
    .double 0.0
