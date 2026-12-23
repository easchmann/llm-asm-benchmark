/* call-id: 323531 */
.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.align 8
c_eps:   .double 1e-99
c_085:   .double 0.85
c_010:   .double 0.10
c_075:   .double 0.75
c_050:   .double 0.50
c_zero:  .double 0.0
c_one:   .double 1.0

.text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # %rdi = n, %rsi = q, %rdx = flat
    testq %rdi, %rdi
    jle   .Lret

    movq  %rdi, %r10           # counter = n
    leaq  112(%rsi), %r8       # r8 -> base of cell 0: q + (0+2)*56

.Lloop:
    # d1 = |p[i+1]-p[i-1]|
    movsd 88(%r8), %xmm0
    subsd -24(%r8), %xmm0
    andpd abs_mask(%rip), %xmm0
    movapd %xmm0, %xmm3        # keep a copy of d1 for z

    # d2 = |p[i+2]-p[i-2]|
    movsd 144(%r8), %xmm1
    subsd -80(%r8), %xmm1
    andpd abs_mask(%rip), %xmm1

    movsd c_eps(%rip), %xmm2
    maxsd %xmm2, %xmm1         # d2' = max(d2, 1e-99)

    divsd %xmm1, %xmm0         # xmm0 = b = d1 / d2'

    movsd c_085(%rip), %xmm4
    subsd %xmm0, %xmm4         # xmm4 = 0.85 - b
    movsd c_010(%rip), %xmm5
    divsd %xmm5, %xmm4         # xmm4 = (0.85-b)/0.10
    movsd c_one(%rip), %xmm5
    minsd %xmm5, %xmm4         # min(1, ...)
    movsd c_zero(%rip), %xmm5
    maxsd %xmm5, %xmm4         # xmm4 = a = max(0, ...)

    # z = d1 / (gamma[i] * p[i])
    movsd 40(%r8), %xmm5       # gamma[i]
    mulsd 32(%r8), %xmm5       # gamma[i]*p[i]
    divsd %xmm5, %xmm3         # xmm3 = z

    # default f = 1
    movsd c_one(%rip), %xmm5

    movsd 64(%r8), %xmm6       # u[i+1]
    comisd 8(%r8), %xmm6       # compare u[i+1] (dst) with u[i] (mem)
    jae   .Lskip               # skip if u[i+1] >= u[i]

    movsd c_075(%rip), %xmm6
    subsd %xmm3, %xmm6         # 0.75 - z
    movsd c_050(%rip), %xmm7
    divsd %xmm7, %xmm6         # (0.75-z)/0.50
    movsd c_one(%rip), %xmm7
    minsd %xmm7, %xmm6         # min(1, ...)
    maxsd %xmm4, %xmm6         # f = max(a, ...)
    movapd %xmm6, %xmm5

.Lskip:
    movsd c_one(%rip), %xmm6
    minsd %xmm6, %xmm5         # flat[i] = min(1, f)
    movsd %xmm5, (%rdx)

    addq  $8, %rdx
    addq  $56, %r8
    decq  %r10
    jnz   .Lloop

.Lret:
    ret
.size ni_flattening, .-ni_flattening
