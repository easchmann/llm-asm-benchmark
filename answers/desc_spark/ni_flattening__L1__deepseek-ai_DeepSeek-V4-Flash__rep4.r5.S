    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q  
    #   rdx = flat
    
    testq %rdi, %rdi
    jle   .Ldone               # if n <= 0, return

    xorq  %rcx, %rcx          # i = 0

.Lloop:
    # Compute base address for cell i
    # q[7*(i+2) + v] => offset = 56*i + 112 bytes from q start
    imulq $56, %rcx, %rax
    leaq  (%rsi,%rax), %r8    # base pointer for cell i (points to q[7*(i+2)])

    # Load pressures (pressure is 5th element, offset 4*8=32 from cell base)
    # p[i-2] at cell i-2, offset from r8: -2*56 + 32 = -80
    movsd  -80(%r8), %xmm0    # p[i-2]
    # p[i-1] at cell i-1, offset from r8: -1*56 + 32 = -24
    movsd  -24(%r8), %xmm1    # p[i-1]
    # p[i] at cell i, offset 32
    movsd  32(%r8), %xmm2     # p[i]
    # p[i+1] at cell i+1, offset: 56+32 = 88
    movsd  88(%r8), %xmm3     # p[i+1]
    # p[i+2] at cell i+2, offset: 112+32 = 144
    movsd  144(%r8), %xmm4    # p[i+2]

    # Compute d1 = |p[i+1] - p[i-1]|
    subsd  %xmm1, %xmm3       # p[i+1] - p[i-1]
    andpd  .Lmask_abs(%rip), %xmm3   # absolute value
    movapd %xmm3, %xmm0       # save d1 in xmm0

    # Compute d2 = |p[i+2] - p[i-2]|
    # Reload the two pressures
    movsd  -80(%r8), %xmm1    # p[i-2]
    movsd  144(%r8), %xmm4    # p[i+2]
    subsd  %xmm1, %xmm4       # p[i+2] - p[i-2]
    andpd  .Lmask_abs(%rip), %xmm4   # absolute
    movapd %xmm4, %xmm1       # d2 in xmm1

    # b = d1 / max(d2, 1e-99)
    movsd  .Lconst_1e99(%rip), %xmm2   # 1e-99
    maxsd  %xmm1, %xmm2       # max(d2, 1e-99)
    movapd %xmm0, %xmm4       # d1
    divsd  %xmm2, %xmm4       # d1 / max(d2, 1e-99) -> b in xmm4

    # z = d1 / (gamma[i] * p[i])
    # gamma is 6th element, offset 5*8=40 from cell base
    movsd  40(%r8), %xmm5     # gamma[i]
    mulsd  32(%r8), %xmm5     # gamma[i] * p[i]
    movapd %xmm0, %xmm3       # d1
    divsd  %xmm5, %xmm3       # z in xmm3

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd  .Lconst_085(%rip), %xmm1   # 0.85
    subsd  %xmm4, %xmm1       # 0.85 - b
    divsd  .Lconst_010(%rip), %xmm1   # (0.85 - b)/0.10
    xorps  %xmm2, %xmm2       # 0.0
    maxsd  %xmm2, %xmm1       # max(0, ...)
    movsd  .Lconst_100(%rip), %xmm2   # 1.0
    minsd  %xmm2, %xmm1       # min(1, ...) -> a in xmm1

    # f = 1
    movsd  .Lconst_100(%rip), %xmm6   # 1.0

    # Compare u[i+1] < u[i]
    # u is 2nd element, offset 1*8=8 from cell base
    movsd  8(%r8), %xmm5      # u[i]
    movsd  64(%r8), %xmm0     # u[i+1] (cell i+1, offset 56+8=64)
    comisd %xmm5, %xmm0       # compare u[i+1] with u[i]
    jae    .Lno_update        # if u[i+1] >= u[i], skip

    # f := max(a, min(1, (0.75 - z) / 0.50))
    movsd  .Lconst_075(%rip), %xmm2   # 0.75
    subsd  %xmm3, %xmm2       # 0.75 - z
    divsd  .Lconst_050(%rip), %xmm2   # (0.75 - z)/0.50
    movsd  .Lconst_100(%rip), %xmm0   # 1.0
    minsd  %xmm0, %xmm2       # min(1, ...)
    maxsd  %xmm1, %xmm2       # max(a, min(...))
    movapd %xmm2, %xmm6       # f = result

.Lno_update:
    # flat[i] = min(1, f)
    movsd  .Lconst_100(%rip), %xmm0   # 1.0
    minsd  %xmm0, %xmm6       # min(1, f)
    movsd  %xmm6, (%rdx,%rcx,8)   # store to flat[i]

    incq   %rcx
    cmpq   %rdi, %rcx
    jl     .Lloop

.Ldone:
    ret
.size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Lconst_1e99: .double 1e-99
.Lconst_085:  .double 0.85
.Lconst_010:  .double 0.10
.Lconst_075:  .double 0.75
.Lconst_050:  .double 0.50
.Lconst_100:  .double 1.0
.Lmask_abs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
