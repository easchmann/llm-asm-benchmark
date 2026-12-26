    .data
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
c_085:
    .double 0.85
c_10:
    .double 10.0
c_075:
    .double 0.75
c_2:
    .double 2.0
c_one:
    .double 1.0
c_zero:
    .double 0.0
c_eps:
    .double 1e-99

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    xor     %r8d, %r8d          # i = 0
    lea     112(%rsi), %r9      # r9 = &q[cell 0] (density field of cell 0)
    mov     %rdx, %r10          # r10 = flat pointer, advances by 8 each iter

.Lloop:
    cmp     %rdi, %r8
    jge     .Ldone

    # d = |p(i+1) - p(i-1)|
    movsd   88(%r9), %xmm0       # p(i+1)
    subsd   -24(%r9), %xmm0      # p(i+1) - p(i-1)
    andpd   abs_mask(%rip), %xmm0   # xmm0 = d

    # denom = max(|p(i+2)-p(i-2)|, eps)
    movsd   144(%r9), %xmm1      # p(i+2)
    subsd   -80(%r9), %xmm1      # p(i+2) - p(i-2)
    andpd   abs_mask(%rip), %xmm1
    maxsd   c_eps(%rip), %xmm1   # xmm1 = denom

    # b = d / denom
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2         # xmm2 = b

    # z = d / (gamma * p(i))
    movsd   40(%r9), %xmm3       # gamma(i)
    mulsd   32(%r9), %xmm3       # gamma(i) * p(i)
    movsd   %xmm0, %xmm4
    divsd   %xmm3, %xmm4         # xmm4 = z

    # term1 = clamp((0.85 - b)/0.10, 0, 1)
    movsd   c_085(%rip), %xmm5
    subsd   %xmm2, %xmm5         # 0.85 - b
    mulsd   c_10(%rip), %xmm5    # /0.10
    maxsd   c_zero(%rip), %xmm5
    minsd   c_one(%rip), %xmm5   # xmm5 = term1

    # term2 = min((0.75 - z)/0.50, 1)
    movsd   c_075(%rip), %xmm6
    subsd   %xmm4, %xmm6         # 0.75 - z
    mulsd   c_2(%rip), %xmm6     # /0.50
    minsd   c_one(%rip), %xmm6   # xmm6 = term2

    # result = max(term1, term2), then cap at 1
    maxsd   %xmm6, %xmm5
    minsd   c_one(%rip), %xmm5

    # check vx(i+1) versus vx(i): keep result when smaller, else result = 1
    movsd   64(%r9), %xmm7       # vx(i+1)
    ucomisd 8(%r9), %xmm7        # compare vx(i+1) with vx(i)
    jb      .Lstore
    movsd   c_one(%rip), %xmm5
.Lstore:
    movsd   %xmm5, (%r10)

    add     $56, %r9
    add     $8, %r10
    inc     %r8
    jmp     .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening
