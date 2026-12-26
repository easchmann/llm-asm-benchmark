.text
.globl ni_flattening

.align 8
.Lc_1e99:    .double 1e-99
.Lc_0p85:    .double 0.85
.Lc_0p10:    .double 0.10
.Lc_1p0:     .double 1.0
.Lc_0p0:     .double 0.0
.Lc_0p75:    .double 0.75
.Lc_0p50:    .double 0.50
.Lc_sgnmask: .quad 0x8000000000000000

ni_flattening:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # q
    movq    %rdx, %r14          # flat

    # Sign mask in xmm11
    movdqa  .Lc_sgnmask(%rip), %xmm11

    # Constants (we'll load as needed, or pre-load some)
    # Pre-load: 1.0 in xmm3, 0.0 in xmm4, 0.85 in xmm5, 0.10 in xmm6, 0.75 in xmm7, 0.50 in xmm8? 
    # That's a lot. Let's just load from memory each time for clarity, or pre-load the ones we reuse.
    
    # I'll pre-load: zero in xmm14, one in xmm15? No, let me just use memory references.

    cmpq    $0, %r12
    jle     .Ldone

    xorl    %eax, %eax

.Lloop:
    leaq    (%r13, %rax, 56), %rbx    # %rbx = &q[7*(i-2+2)*8] = &cell(i-2) start

    # dp = abs(Q(i+1,PRES) - Q(i-1,PRES))
    # Q(i-1,PRES): rbx+56+32 = rbx+88
    # Q(i+1,PRES): rbx+168+32 = rbx+200
    movsd   88(%rbx),  %xmm7
    movsd   200(%rbx), %xmm8
    subsd   %xmm7, %xmm8
    ucomisd .Lc_0p0(%rip), %xmm8
    jns     .Ldp_abs
    andpd   %xmm11, %xmm8
.Ldp_abs:
    movapd  %xmm8, %xmm12         # |dp| in xmm12

    # dp2 = abs(Q(i+2,PRES) - Q(i-2,PRES))
    # Q(i-2,PRES): rbx+32
    # Q(i+2,PRES): rbx+224+32 = rbx+256
    movsd   32(%rbx),  %xmm9
    movsd   256(%rbx), %xmm10
    subsd   %xmm9, %xmm10
    ucomisd .Lc_0p0(%rip), %xmm10
    jns     .Ldp2_abs
    andpd   %xmm11, %xmm10
.Ldp2_abs:

    # b = |dp| / (|dp2| > 1e-99 ? |dp2| : 1e-99)
    ucomisd .Lc_1e99(%rip), %xmm10
    jbe     .Lb_small
    movapd  %xmm12, %xmm8
    divsd   %xmm10, %xmm8
    jmp     .Lb_done
.Lb_small:
    movapd  %xmm12, %xmm8
    divsd   .Lc_1e99(%rip), %xmm8
.Lb_done:
    # b in xmm8

    # z = |dp| / (Q(i,GAMC) * Q(i,PRES))
    # Q(i,GAMC): rbx+112+40 = rbx+152
    # Q(i,PRES): rbx+112+32 = rbx+144
    movsd   152(%rbx), %xmm7
    movsd   144(%rbx), %xmm9
    mulsd   %xmm9, %xmm7
    movapd  %xmm12, %xmm8
    divsd   %xmm7, %xmm8
    movapd  %xmm8, %xmm13         # z in xmm13

    # a = (0.85 - b) / 0.10
    movsd   .Lc_0p85(%rip), %xmm7
    subsd   %xmm8, %xmm7          # 0.85 - b
    divsd   .Lc_0p10(%rip), %xmm7

    # clamp a to [0, 1]
    ucomisd .Lc_1p0(%rip), %xmm7
    jae     .La_hi
    movsd   .Lc_1p0(%rip), %xmm7
.La_hi:
    ucomisd .Lc_0p0(%rip), %xmm7
    ja      .La_lo
    xorpd   %xmm7, %xmm7
.La_lo:
    # a in xmm7

    # f = 1.0
    movsd   .Lc_1p0(%rip), %xmm8

    # if Q(i+1,VELX) < Q(i,VELX):
    # Q(i+1,VELX): rbx+168+8 = rbx+176
    # Q(i,VELX):   rbx+112+8 = rbx+120
    movsd   176(%rbx), %xmm9
    movsd   120(%rbx), %xmm10
    ucomisd %xmm10, %xmm9
    jae     .Lf_skip

    # fz = (0.75 - z) / 0.50
    movsd   .Lc_0p75(%rip), %xmm9
    subsd   %xmm13, %xmm9         # 0.75 - z
    divsd   .Lc_0p50(%rip), %xmm9

    # fz = fz < 1.0 ? fz : 1.0
    ucomisd .Lc_1p0(%rip), %xmm9
    jae     .Lfz_hi
    movsd   .Lc_1p0(%rip), %xmm9
.Lfz_hi:
    # fz in xmm9

    # f = a > fz ? a : fz
    ucomisd %xmm9, %xmm7         # compare a with fz
    ja      .Lf_a
    movapd  %xmm9, %xmm8        # f = fz
    jmp     .Lf_done
.Lf_a:
    movapd  %xmm7, %xmm8        # f = a
.Lf_done:

.Lf_skip:
    # flat[i] = f < 1.0 ? f : 1.0
    ucomisd .Lc_1p0(%rip), %xmm8
    jae     .Lf_final
    movsd   .Lc_1p0(%rip), %xmm8
.Lf_final:
    movsd   %xmm8, (%r14, %rax, 8)

    incq    %rax
    cmpq    %r12, %rax
    jl      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
