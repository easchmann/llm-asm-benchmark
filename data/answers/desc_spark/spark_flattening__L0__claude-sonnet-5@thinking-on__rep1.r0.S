# spark_flattening: x86-64 AT&T syntax, SysV ABI
#
# void spark_flattening(long n, const double *q, double *flat)
#
# rdi = n, rsi = q, rdx = flat

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lone:
    .double 1.0
.Leps:
    .double 1e-99
.Lc85:
    .double 0.85
.Linv10:
    .double 10.0          # 1 / 0.10
.Lc75:
    .double 0.75
.Linv50:
    .double 2.0            # 1 / 0.50
.Lzero:
    .double 0.0

    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # save callee-saved registers we use
    pushq %rbx
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Ldone

    movq  %rsi, %rbx        # rbx = q
    movq  %rdx, %r14        # r14 = flat
    movq  %rdi, %r15        # r15 = n

    movsd .Lone(%rip),   %xmm8     # 1.0
    movsd .Leps(%rip),   %xmm9     # 1e-99
    movsd .Lc85(%rip),   %xmm10    # 0.85
    movsd .Linv10(%rip), %xmm11    # 10.0
    movsd .Lc75(%rip),   %xmm12    # 0.75
    movsd .Linv50(%rip), %xmm13    # 2.0
    movsd .Lzero(%rip),  %xmm14    # 0.0

    xorq %r8, %r8            # i = 0
.Louter:
    movsd %xmm8, %xmm0        # m = 1.0
    leaq -1(%r8), %r9         # ii = i - 1
    movq $3, %r10              # 3 inner iterations

.Linner:
    # p_ii = q + 56*ii + 168  (address of Q(ii, 0))
    movq %r9, %rax
    imulq $56, %rax
    addq %rbx, %rax
    addq $168, %rax

    # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    movsd 88(%rax), %xmm1
    movsd -24(%rax), %xmm2
    subsd %xmm2, %xmm1

    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    movsd 144(%rax), %xmm3
    movsd -80(%rax), %xmm4
    subsd %xmm4, %xmm3

    # ad = fabs(dp), ad2 = fabs(dp2)
    movapd %xmm1, %xmm5
    andpd  .Labsmask(%rip), %xmm5
    movapd %xmm3, %xmm6
    andpd  .Labsmask(%rip), %xmm6

    # ad2 = max(ad2, 1e-99)
    maxsd %xmm9, %xmm6

    # beta = ad / ad2
    movapd %xmm5, %xmm7
    divsd  %xmm6, %xmm7

    # z = ad / (Q(ii,GAMC) * Q(ii,PRES))
    movsd 40(%rax), %xmm1       # GAMC
    movsd 32(%rax), %xmm2       # PRES
    mulsd %xmm2, %xmm1
    movapd %xmm5, %xmm2
    divsd %xmm1, %xmm2          # xmm2 = z

    # f = (0.85 - beta) / 0.10, clamped to [0,1]
    movapd %xmm10, %xmm1
    subsd  %xmm7, %xmm1
    mulsd  %xmm11, %xmm1
    minsd  %xmm8, %xmm1
    maxsd  %xmm14, %xmm1

    # if Q(ii+1,VELX) < Q(ii-1,VELX)
    movsd 64(%rax), %xmm3
    movsd -48(%rax), %xmm4
    comisd %xmm4, %xmm3
    jae .Lelse

    # fz = (0.75 - z) / 0.50, clamp to <=1.0
    movapd %xmm12, %xmm5
    subsd  %xmm2, %xmm5
    mulsd  %xmm13, %xmm5
    minsd  %xmm8, %xmm5
    maxsd  %xmm5, %xmm1          # f = max(f, fz)
    jmp .Lmergef
.Lelse:
    movsd %xmm8, %xmm1           # f = 1.0
.Lmergef:
    minsd %xmm1, %xmm0            # m = min(m, f)

    incq %r9
    decq %r10
    jnz .Linner

    movsd %xmm0, (%r14,%r8,8)
    incq %r8
    cmpq %r15, %r8
    jl .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %rbx
    ret

    .size spark_flattening, .-spark_flattening
