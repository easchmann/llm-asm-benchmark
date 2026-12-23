# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
# Cell i starts at byte offset 56*(i+2) in q. Offsets inside a cell:
#   +8 = x-velocity, +32 = pressure, +40 = gamma.

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        leaq    112(%rsi), %rax                 # rax -> cell 0

        movapd  .Labsmask(%rip), %xmm15         # sign-clear mask
        movsd   .Ltiny(%rip), %xmm14            # 1e-99
        movsd   .Lone(%rip), %xmm13             # 1.0
        xorpd   %xmm12, %xmm12                  # 0.0
        movsd   .L085(%rip), %xmm11             # 0.85
        movsd   .L010(%rip), %xmm10             # 0.10
        movsd   .L075(%rip), %xmm9              # 0.75
        movsd   .L050(%rip), %xmm8              # 0.50

        xorl    %ecx, %ecx                      # i = 0
.Lloop:
        # The default result is 1.0. It is kept when vx(i+1) >= vx(i) or unordered.
        movsd   8(%rax), %xmm5                  # vx(i)
        ucomisd 64(%rax), %xmm5                 # compare vx(i) with vx(i+1)
        jbe     .Lstore_one                     # not (vx(i) > vx(i+1))

        # d = |p(i+1) - p(i-1)|
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   %xmm15, %xmm0

        # den = max(|p(i+2) - p(i-2)|, 1e-99)
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   %xmm15, %xmm1
        maxsd   %xmm14, %xmm1

        # b = d / den
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2

        # z = d / (gamma_i * p_i)
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4

        # f1 = clamp((0.85 - b) / 0.10, 0, 1)
        movapd  %xmm11, %xmm6
        subsd   %xmm2, %xmm6
        divsd   %xmm10, %xmm6
        maxsd   %xmm12, %xmm6
        minsd   %xmm13, %xmm6

        # f2 = min((0.75 - z) / 0.50, 1)
        movapd  %xmm9, %xmm7
        subsd   %xmm4, %xmm7
        divsd   %xmm8, %xmm7
        minsd   %xmm13, %xmm7

        # flat = min(max(f1, f2), 1)
        maxsd   %xmm7, %xmm6
        minsd   %xmm13, %xmm6
        movsd   %xmm6, (%rdx,%rcx,8)
        jmp     .Lnext

.Lstore_one:
        movsd   %xmm13, (%rdx,%rcx,8)

.Lnext:
        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
        .double 1e-99
.Lone:
        .double 1.0
.L085:
        .double 0.85
.L010:
        .double 0.10
.L075:
        .double 0.75
.L050:
        .double 0.50

        .section .note.GNU-stack,"",@progbits
