# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
# Each cell is 7 doubles (56 bytes). %rax points at cell i, which starts at
# q + 56*(i+2). Byte offsets within a cell: VELX = 8, PRES = 32, GAMC = 40.

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        lea     112(%rsi), %rax                 # %rax -> cell 0
        xor     %ecx, %ecx                      # i = 0
        movsd   .Labsmask(%rip), %xmm8          # mask that clears the sign bit
        movsd   .Ltiny(%rip), %xmm9             # 1e-99
        movsd   .Lone(%rip), %xmm10             # 1.0
        pxor    %xmm11, %xmm11                  # 0.0
        movsd   .L085(%rip), %xmm12             # 0.85
        movsd   .L010(%rip), %xmm13             # 0.10
        movsd   .L075(%rip), %xmm14             # 0.75
        movsd   .L050(%rip), %xmm15             # 0.50
.Lloop:
        # dp = |P(i+1) - P(i-1)|
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   %xmm8, %xmm0
        # dp2 = |P(i+2) - P(i-2)|
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   %xmm8, %xmm1
        # denom = dp2 > 1e-99 ? dp2 : 1e-99
        maxsd   %xmm9, %xmm1
        # b = dp / denom
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        # a = clamp((0.85 - b) / 0.10, 0, 1)
        movapd  %xmm12, %xmm3
        subsd   %xmm2, %xmm3
        divsd   %xmm13, %xmm3
        minsd   %xmm10, %xmm3
        maxsd   %xmm11, %xmm3
        # f = 1.0 unless VELX(i+1) < VELX(i)
        movapd  %xmm10, %xmm5
        movsd   8(%rax), %xmm6                  # VELX(i)
        ucomisd 64(%rax), %xmm6                 # VELX(i) > VELX(i+1) ?
        jbe     .Lstore                         # not taken if unordered
        # z = dp / (GAMC(i) * PRES(i))
        movsd   40(%rax), %xmm4
        mulsd   32(%rax), %xmm4
        divsd   %xmm4, %xmm0
        # fz = min((0.75 - z) / 0.50, 1)
        movapd  %xmm14, %xmm5
        subsd   %xmm0, %xmm5
        divsd   %xmm15, %xmm5
        minsd   %xmm10, %xmm5
        # f = a > fz ? a : fz
        maxsd   %xmm5, %xmm3
        movapd  %xmm3, %xmm5
.Lstore:
        # flat[i] = f < 1 ? f : 1
        minsd   %xmm10, %xmm5
        movsd   %xmm5, (%rdx,%rcx,8)
        add     $56, %rax
        inc     %rcx
        cmp     %rdi, %rcx
        jl      .Lloop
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
