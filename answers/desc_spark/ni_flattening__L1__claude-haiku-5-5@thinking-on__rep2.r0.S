# ni_flattening: x86-64 System V, GNU as (AT&T syntax)
#   void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# Cell i is at q + 56*(i+2) bytes. With r8 = q + 56*i + 112 (the center
# cell i), the needed values are at fixed offsets from r8:
#   p[i-2] = -80, p[i-1] = -24, p[i] = +32, p[i+1] = +88, p[i+2] = +144
#   u[i]   = +8,  u[i+1] = +64
#   gamma[i] = +40
# Uses only SSE2 scalar double instructions. No calls, no stack use.

        .section .rodata
        .p2align 4
absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .p2align 3
c_one:  .double 1.0
c_zero: .double 0.0
c_tiny: .double 1e-99
c_085:  .double 0.85
c_010:  .double 0.10
c_075:  .double 0.75
c_050:  .double 0.50

        .text
        .globl ni_flattening
        .type  ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        xorl    %ecx, %ecx              # i = 0
        leaq    112(%rsi), %r8          # r8 = &cell i (center)

.Lloop:
        # d1 = |p[i+1] - p[i-1]|
        movsd   88(%r8), %xmm0
        subsd   -24(%r8), %xmm0
        andpd   absmask(%rip), %xmm0    # xmm0 = d1

        # d2 = |p[i+2] - p[i-2]|
        movsd   144(%r8), %xmm1
        subsd   -80(%r8), %xmm1
        andpd   absmask(%rip), %xmm1    # xmm1 = d2

        # b = d1 / max(d2, 1e-99)
        maxsd   c_tiny(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # xmm2 = b

        # z = d1 / (gamma[i] * p[i])
        movsd   40(%r8), %xmm3          # gamma
        mulsd   32(%r8), %xmm3          # gamma * p[i]
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # xmm4 = z

        # a = max(0, min(1, (0.85 - b) / 0.10))
        movsd   c_085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   c_010(%rip), %xmm5
        minsd   c_one(%rip), %xmm5
        maxsd   c_zero(%rip), %xmm5     # xmm5 = a

        # f = 1; if u[i+1] < u[i]: f = max(a, min(1, (0.75 - z)/0.50))
        movsd   c_one(%rip), %xmm6
        movsd   64(%r8), %xmm7          # u[i+1]
        ucomisd 8(%r8), %xmm7           # compare u[i+1] with u[i]
        jae     .Lstore                 # skip if !(u[i+1] < u[i])
        movsd   c_075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   c_050(%rip), %xmm6
        minsd   c_one(%rip), %xmm6
        maxsd   %xmm5, %xmm6            # xmm6 = f

.Lstore:
        minsd   c_one(%rip), %xmm6      # flat[i] = min(1, f)
        movsd   %xmm6, (%rdx,%rcx,8)

        addq    $56, %r8                # next cell
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop

.Ldone:
        ret

        .size ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
