    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    xorl %r8d, %r8d             # i = 0

.Louter_loop:
    cmp %rdi, %r8
    jge .Ldone

    movsd .Lone(%rip), %xmm15   # m = 1.0

    leaq -1(%r8), %r10          # j = i-1
    jmp .Linner_entry

.Linner_loop:
    # base pointer for cell j
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax
    leaq (%rsi,%rax,8), %r9     # r9 = q + 7*(j+3)*8

    # p[j+1], p[j-1]
    movsd 88(%r9), %xmm0        # p[j+1]  (offset 11*8=88)
    movsd -24(%r9), %xmm1       # p[j-1]  (offset -3*8=-24)
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   # d1 = |p[j+1]-p[j-1]|

    # p[j+2], p[j-2]
    movsd 144(%r9), %xmm2       # p[j+2]  (offset 18*8=144)
    movsd -80(%r9), %xmm3       # p[j-2]  (offset -10*8=-80)
    subsd %xmm3, %xmm2
    andpd .Labsmask(%rip), %xmm2   # d2 = |p[j+2]-p[j-2]|

    # beta = d1 / max(d2, 1e-99)
    movsd .L1e99(%rip), %xmm4
    maxsd %xmm4, %xmm2
    divsd %xmm2, %xmm0          # xmm0 = beta

    movapd %xmm0, %xmm8          # save beta

    # compute z = d1 / (gamma[j] * p[j])
    # recompute d1
    movsd 88(%r9), %xmm0
    movsd -24(%r9), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0   # d1

    movsd 40(%r9), %xmm5        # gamma[j]  (offset 5*8=40)
    movsd 32(%r9), %xmm6        # p[j]      (offset 4*8=32)
    mulsd %xmm6, %xmm5
    divsd %xmm5, %xmm0          # z

    # f0 = max(0, min(1, (0.85 - beta) / 0.10))
    movsd .Lc85(%rip), %xmm1
    subsd %xmm8, %xmm1
    movsd .Lc10(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd .Lone(%rip), %xmm3
    minsd %xmm3, %xmm1
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm1          # xmm1 = f0

    # compare u[j+1] and u[j-1]
    movsd 64(%r9), %xmm2        # u[j+1]   (offset 8*8=64)
    movsd -48(%r9), %xmm3       # u[j-1]   (offset -6*8=-48)
    ucomisd %xmm3, %xmm2
    jae .Lno_ufix

    # u[j+1] < u[j-1] => f = max(f0, min(1, (0.75 - z)/0.50))
    movsd .Lc75(%rip), %xmm4
    subsd %xmm0, %xmm4
    movsd .Lc50(%rip), %xmm5
    divsd %xmm5, %xmm4
    movsd .Lone(%rip), %xmm6
    minsd %xmm6, %xmm4
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm4
    maxsd %xmm1, %xmm4
    jmp .Lafter_fix

.Lno_ufix:
    movsd .Lone(%rip), %xmm4    # f = 1

.Lafter_fix:
    minsd %xmm4, %xmm15         # m = min(m, f)

    incq %r10

.Linner_entry:
    leaq 1(%r8), %rax
    cmp %rax, %r10
    jle .Linner_loop

    movsd %xmm15, (%rdx,%r8,8)  # flat[i] = m

    incq %r8
    jmp .Louter_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lone:
    .double 1.0
.L1e99:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc50:
    .double 0.50
.Lc10:
    .double 0.10

    .text
.Lfunc_end:
    .size spark_flattening, .Lfunc_end - spark_flattening
