        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

# Compute f for the cell whose base pointer is in %rax; result in \out.
# Clobbers xmm1-xmm3 (and \out). Cell stride 56 bytes; VELX=8, PRES=32, GAMC=40.
.macro FLATF out
        movsd   88(%rax), %xmm1          # P(j+1)
        subsd   -24(%rax), %xmm1         # - P(j-1)
        andpd   %xmm8, %xmm1             # ad
        movsd   144(%rax), %xmm2         # P(j+2)
        subsd   -80(%rax), %xmm2         # - P(j-2)
        andpd   %xmm8, %xmm2             # ad2
        maxsd   %xmm9, %xmm2             # ad2 > 1e-99 ? ad2 : 1e-99
        movapd  %xmm1, %xmm3
        divsd   %xmm2, %xmm3             # beta
        movapd  %xmm10, \out
        subsd   %xmm3, \out              # 0.85 - beta
        divsd   %xmm11, \out             # / (0.85-0.75)
        minsd   %xmm14, \out             # f < 1 ? f : 1
        maxsd   %xmm15, \out             # f > 0 ? f : 0
        movsd   64(%rax), %xmm2          # u(j+1)
        movsd   -48(%rax), %xmm3         # u(j-1)
        ucomisd %xmm2, %xmm3
        ja      1f                       # u(j-1) > u(j+1)  <=> u(j+1) < u(j-1)
        movapd  %xmm14, \out             # f = 1.0
        jmp     2f
1:
        movsd   40(%rax), %xmm3          # gamc
        mulsd   32(%rax), %xmm3          # gamc * p
        divsd   %xmm3, %xmm1             # z
        movapd  %xmm12, %xmm2
        subsd   %xmm1, %xmm2             # 0.75 - z
        divsd   %xmm13, %xmm2            # / (0.75-0.25)
        minsd   %xmm14, %xmm2            # fz < 1 ? fz : 1
        maxsd   %xmm2, \out              # f > fz ? f : fz
2:
.endm

spark_flattening:
        movapd  .Labsmask(%rip), %xmm8
        movsd   .Ltiny(%rip), %xmm9
        movsd   .Lc085(%rip), %xmm10
        movsd   .Lc075(%rip), %xmm12
        movsd   .Lc025(%rip), %xmm13
        movapd  %xmm10, %xmm11
        subsd   %xmm12, %xmm11           # 0.85 - 0.75
        movapd  %xmm12, %xmm0
        subsd   %xmm13, %xmm0            # 0.75 - 0.25
        movapd  %xmm0, %xmm13
        movsd   .Lone(%rip), %xmm14
        xorpd   %xmm15, %xmm15

        leaq    112(%rsi), %rax          # cell -1
        FLATF   %xmm4                    # f(-1)
        addq    $56, %rax                # cell 0
        FLATF   %xmm5                    # f(0)

        xorl    %ecx, %ecx
.Lloop:
        addq    $56, %rax                # cell i+1
        FLATF   %xmm0                    # f(i+1)
        movapd  %xmm14, %xmm6            # m = 1.0
        minsd   %xmm4, %xmm6
        minsd   %xmm5, %xmm6
        minsd   %xmm0, %xmm6
        movsd   %xmm6, (%rdx,%rcx,8)
        movapd  %xmm5, %xmm4
        movapd  %xmm0, %xmm5
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
        .double 1e-99
.Lc085:
        .double 0.85
.Lc075:
        .double 0.75
.Lc025:
        .double 0.25
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
