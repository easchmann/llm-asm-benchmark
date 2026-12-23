# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
# Each cell holds 7 doubles (56 bytes). Cell i starts at q + 56*(i+2).
# Offsets within a cell: x-velocity = 8, pressure = 32, gamma = 40.

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        leaq    112(%rsi), %rax          # rax -> start of cell 0
        xorl    %ecx, %ecx               # i = 0

        # Keep the constants in registers for the whole loop
        movapd  .Labsmask(%rip), %xmm8   # mask that clears the sign bit
        movsd   .Ltiny(%rip), %xmm9      # 1e-99
        movsd   .Lc085(%rip), %xmm10     # 0.85
        movsd   .Lc010(%rip), %xmm11     # 0.10
        movsd   .Lc075(%rip), %xmm12     # 0.75
        movsd   .Lc2(%rip), %xmm13       # 2.0  (dividing by 0.5 is exact as *2)
        movsd   .Lc1(%rip), %xmm14       # 1.0
        xorpd   %xmm15, %xmm15           # 0.0

.Lloop:
        # d = |p(i+1) - p(i-1)|
        movsd   88(%rax), %xmm0          # p(i+1): 56+32
        subsd   -24(%rax), %xmm0         # p(i-1): -56+32
        andpd   %xmm8, %xmm0

        # denominator = max(|p(i+2) - p(i-2)|, 1e-99)
        movsd   144(%rax), %xmm1         # p(i+2): 112+32
        subsd   -80(%rax), %xmm1         # p(i-2): -112+32
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1

        # b = d / denominator
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2

        # z = d / (gamma_i * p_i)
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4

        # f1 = (0.85 - b) / 0.10, clamped to [0, 1]
        movapd  %xmm10, %xmm5
        subsd   %xmm2, %xmm5
        divsd   %xmm11, %xmm5
        maxsd   %xmm15, %xmm5
        minsd   %xmm14, %xmm5

        # f2 = (0.75 - z) / 0.5, capped at 1
        movapd  %xmm12, %xmm6
        subsd   %xmm4, %xmm6
        mulsd   %xmm13, %xmm6
        minsd   %xmm14, %xmm6

        # f = min(max(f1, f2), 1)
        maxsd   %xmm6, %xmm5
        minsd   %xmm14, %xmm5

        # If vx(i+1) < vx(i), keep f; otherwise use 1.0
        movsd   64(%rax), %xmm7          # vx(i+1): 56+8
        ucomisd 8(%rax), %xmm7           # compare vx(i+1) with vx(i)
        jb      .Lstore
        movapd  %xmm14, %xmm5
.Lstore:
        movsd   %xmm5, (%rdx,%rcx,8)

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 4
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc010:
        .double 0.10
.Lc075:
        .double 0.75
.Lc2:
        .double 2.0
.Lc1:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
