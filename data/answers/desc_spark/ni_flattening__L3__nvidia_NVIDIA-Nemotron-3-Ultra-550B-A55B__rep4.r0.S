.section .rodata
.align 16
const_0_85:    .double 0.85
const_10:      .double 10.0
const_0_75:    .double 0.75
const_2:       .double 2.0
const_1:       .double 1.0
const_1e_99:   .double 1e-99
const_0:       .double 0.0
abs_mask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    test    %rdi, %rdi
    jle     .Lend

    # Load constants into XMM registers (caller-saved, no need to preserve)
    movsd   const_0_85(%rip), %xmm10
    movsd   const_10(%rip),   %xmm11
    movsd   const_0_75(%rip), %xmm12
    movsd   const_2(%rip),    %xmm13
    movsd   const_1(%rip),    %xmm14
    movsd   const_1e_99(%rip),%xmm15
    movsd   const_0(%rip),    %xmm9
    movapd  abs_mask(%rip),   %xmm8

    # base_q = q + 112 (offset for cell 0: 7*(0+2)*8 = 112)
    lea     112(%rsi), %r8

    xor     %rax, %rax                # i = 0

.Lloop:
    # cell_i = base_q + 56*i
    lea     (%r8,%rax,8), %r9         # %r9 = base_q + 8*i
    lea     (%r9,%rax,8), %r9         # %r9 = base_q + 56*i  (since 56 = 8*7)

    # Load required values for cell i
    movsd   32(%r9),  %xmm0   # p_i      (pressure)
    movsd   88(%r9),  %xmm1   # p_i1
    movsd   -24(%r9), %xmm2   # p_im1
    movsd   144(%r9), %xmm3   # p_i2
    movsd   -80(%r9), %xmm4   # p_im2
    movsd   40(%r9),  %xmm5   # gamma_i
    movsd   8(%r9),   %xmm6   # vx_i
    movsd   64(%r9),  %xmm7   # vx_i1

    # d = fabs(p_i1 - p_im1)
    subsd   %xmm2, %xmm1
    andpd   %xmm8, %xmm1            # %xmm1 = d
    movsd   %xmm1, %xmm2            # save d in %xmm2

    # denom_b = fabs(p_i2 - p_im2), at least 1e-99
    subsd   %xmm4, %xmm3
    andpd   %xmm8, %xmm3
    maxsd   %xmm15, %xmm3           # %xmm3 = denom_b

    # b = d / denom_b
    divsd   %xmm3, %xmm1            # %xmm1 = b

    # z = d / (gamma_i * p_i)
    mulsd   %xmm0, %xmm5            # %xmm5 = gamma_i * p_i
    divsd   %xmm5, %xmm2            # %xmm2 = z

    # Condition: if (vx_i1 < vx_i)
    ucomisd %xmm6, %xmm7            # compare vx_i (xmm6) and vx_i1 (xmm7)
    jae     .Lset_one               # if vx_i1 >= vx_i, jump

.Lcompute:
    # A = (0.85 - b) * 10
    movsd   %xmm10, %xmm3
    subsd   %xmm1, %xmm3
    mulsd   %xmm11, %xmm3           # %xmm3 = A

    # Clamp A to [0, 1]
    maxsd   %xmm9, %xmm3
    minsd   %xmm14, %xmm3           # %xmm3 = A_clamped

    # B = (0.75 - z) * 2
    movsd   %xmm12, %xmm4
    subsd   %xmm2, %xmm4
    mulsd   %xmm13, %xmm4           # %xmm4 = B

    # Cap B at 1
    minsd   %xmm14, %xmm4           # %xmm4 = B_capped

    # result = max(A_clamped, B_capped), then cap at 1
    maxsd   %xmm4, %xmm3
    minsd   %xmm14, %xmm3           # %xmm3 = flat[i]

    movsd   %xmm3, (%rdx,%rax,8)    # store
    jmp     .Lnext

.Lset_one:
    movsd   %xmm14, (%rdx,%rax,8)   # store 1.0

.Lnext:
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lloop

.Lend:
    ret
.size ni_flattening, .-ni_flattening
