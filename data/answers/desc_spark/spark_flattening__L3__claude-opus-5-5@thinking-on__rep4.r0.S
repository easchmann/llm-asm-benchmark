# void spark_flattening(long n, const double *q, double *flat)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
#
# Each cell holds 7 doubles (56 bytes). Offsets relative to cell j:
#   u[j-1] = -48   p[j-1] = -24   p[j-2] = -80
#   p[j]   =  32   gamma[j] = 40
#   u[j+1] =  64   p[j+1] =  88   p[j+2] = 144

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:  .double 1e-99
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lc025:  .double 0.25
.Lone:   .double 1.0

        .text

# Computes the per-cell value for the cell at \ptr. The result goes to xmm0.
# Uses xmm0-xmm5 as scratch.
.macro FLATVAL ptr
        movsd   88(\ptr), %xmm0
        subsd   -24(\ptr), %xmm0
        andpd   %xmm8, %xmm0            # d = |p[j+1]-p[j-1]|
        movsd   144(\ptr), %xmm1
        subsd   -80(\ptr), %xmm1
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1            # max(|p[j+2]-p[j-2]|, 1e-99)
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2            # beta
        movsd   40(\ptr), %xmm3
        mulsd   32(\ptr), %xmm3         # gamma * p
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4            # z
        movapd  %xmm10, %xmm5
        subsd   %xmm2, %xmm5
        divsd   %xmm11, %xmm5           # (0.85-beta)/(0.85-0.75)
        maxsd   %xmm15, %xmm5
        minsd   %xmm14, %xmm5           # clamp to [0,1]
        movapd  %xmm12, %xmm2
        subsd   %xmm4, %xmm2
        divsd   %xmm13, %xmm2           # (0.75-z)/(0.75-0.25)
        minsd   %xmm14, %xmm2           # cap at 1
        maxsd   %xmm2, %xmm5            # larger of the two
        movsd   64(\ptr), %xmm0         # u[j+1]
        movsd   -48(\ptr), %xmm1        # u[j-1]
        cmpltsd %xmm1, %xmm0            # mask = u[j+1] < u[j-1]
        andpd   %xmm0, %xmm5
        andnpd  %xmm14, %xmm0
        orpd    %xmm5, %xmm0            # mask ? value : 1.0
.endm

        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        movapd  .Labsmask(%rip), %xmm8
        movsd   .Ltiny(%rip), %xmm9
        movsd   .Lc085(%rip), %xmm10
        movapd  %xmm10, %xmm11
        subsd   .Lc075(%rip), %xmm11    # 0.85 - 0.75
        movsd   .Lc075(%rip), %xmm12
        movapd  %xmm12, %xmm13
        subsd   .Lc025(%rip), %xmm13    # 0.75 - 0.25
        movsd   .Lone(%rip), %xmm14
        xorpd   %xmm15, %xmm15

        leaq    112(%rsi), %rax         # cell -1
        FLATVAL %rax
        movapd  %xmm0, %xmm6            # f(-1)
        addq    $56, %rax               # cell 0
        FLATVAL %rax
        movapd  %xmm0, %xmm7            # f(0)

        xorl    %ecx, %ecx
.Lloop:
        addq    $56, %rax               # cell i+1
        FLATVAL %rax                    # xmm0 = f(i+1)
        movapd  %xmm6, %xmm1
        minsd   %xmm7, %xmm1
        minsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdx,%rcx,8)
        movapd  %xmm7, %xmm6
        movapd  %xmm0, %xmm7
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop
        ret
        .size   spark_flattening, .-spark_flattening

        .section .note.GNU-stack,"",@progbits
