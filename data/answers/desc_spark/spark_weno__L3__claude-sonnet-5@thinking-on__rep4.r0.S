    .section .rodata
    .align 16
ABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
TWO:    .double 2.0
THREE:  .double 3.0
FOUR:   .double 4.0
FIVE:   .double 5.0
SIX:    .double 6.0
SEVEN:  .double 7.0
ELEVEN: .double 11.0
C1312:  .double 1.0833333333333333
C14:    .double 0.25
EPS:    .double 1e-36
ONE:    .double 1.0
PT1:    .double 0.1
PT6:    .double 0.6
PT3:    .double 0.3
ZERO:   .double 0.0

    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    # rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
    movsd %xmm0, %xmm14          # smalldens
    movsd %xmm1, %xmm15          # smallpres

    xor  %r9, %r9                # i = 0
.Louter:
    cmp  %rdi, %r9
    jge  .Lend

    movsd (%rdx), %xmm13         # flat[i]

    xor  %r10, %r10              # offset (v*8) = 0
.Linner:
    cmp  $56, %r10
    jge  .Linner_done

    movsd   (%rsi,%r10), %xmm2       # s0
    movsd 56(%rsi,%r10), %xmm3       # s1
    movsd 112(%rsi,%r10), %xmm4      # s2
    movsd 168(%rsi,%r10), %xmm5      # s3
    movsd 224(%rsi,%r10), %xmm6      # s4

    # ---- b1 ----
    movsd %xmm2, %xmm0
    movsd %xmm3, %xmm1
    mulsd TWO(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm0, %xmm0
    mulsd C1312(%rip), %xmm0

    movsd %xmm2, %xmm1
    movsd %xmm3, %xmm7
    mulsd FOUR(%rip), %xmm7
    subsd %xmm7, %xmm1
    movsd %xmm4, %xmm7
    mulsd THREE(%rip), %xmm7
    addsd %xmm7, %xmm1
    mulsd %xmm1, %xmm1
    mulsd C14(%rip), %xmm1

    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm7           # b1

    # ---- b2 ----
    movsd %xmm3, %xmm0
    movsd %xmm4, %xmm1
    mulsd TWO(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0
    mulsd C1312(%rip), %xmm0

    movsd %xmm3, %xmm1
    subsd %xmm5, %xmm1
    mulsd %xmm1, %xmm1
    mulsd C14(%rip), %xmm1

    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm8           # b2

    # ---- b3 ----
    movsd %xmm4, %xmm0
    movsd %xmm5, %xmm1
    mulsd TWO(%rip), %xmm1
    subsd %xmm1, %xmm0
    addsd %xmm6, %xmm0
    mulsd %xmm0, %xmm0
    mulsd C1312(%rip), %xmm0

    movsd %xmm4, %xmm1
    mulsd THREE(%rip), %xmm1
    movsd %xmm5, %xmm9
    mulsd FOUR(%rip), %xmm9
    subsd %xmm9, %xmm1
    addsd %xmm6, %xmm1
    mulsd %xmm1, %xmm1
    mulsd C14(%rip), %xmm1

    addsd %xmm1, %xmm0
    movsd %xmm0, %xmm9           # b3

    # tau = |b1 - b3|
    movsd %xmm7, %xmm10
    subsd %xmm9, %xmm10
    andpd ABSMASK(%rip), %xmm10

    # c1
    movsd %xmm7, %xmm0
    addsd EPS(%rip), %xmm0
    movsd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd ONE(%rip), %xmm1
    movsd %xmm1, %xmm11          # c1

    # c2
    movsd %xmm8, %xmm0
    addsd EPS(%rip), %xmm0
    movsd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd ONE(%rip), %xmm1
    movsd %xmm1, %xmm12          # c2

    # c3
    movsd %xmm9, %xmm0
    addsd EPS(%rip), %xmm0
    movsd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd ONE(%rip), %xmm1
    movsd %xmm1, %xmm9           # c3

    # r1 = (2 s0 - 7 s1 + 11 s2)/6
    movsd %xmm2, %xmm0
    mulsd TWO(%rip), %xmm0
    movsd %xmm3, %xmm1
    mulsd SEVEN(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm4, %xmm1
    mulsd ELEVEN(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd SIX(%rip), %xmm0
    movsd %xmm0, %xmm7            # r1

    # r2 = (-s1 + 5 s2 + 2 s3)/6
    movsd %xmm4, %xmm0
    mulsd FIVE(%rip), %xmm0
    movsd %xmm5, %xmm1
    mulsd TWO(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm3, %xmm0
    divsd SIX(%rip), %xmm0
    movsd %xmm0, %xmm8            # r2

    # r3 = (2 s2 + 5 s3 - s4)/6
    movsd %xmm4, %xmm0
    mulsd TWO(%rip), %xmm0
    movsd %xmm5, %xmm1
    mulsd FIVE(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm6, %xmm0
    divsd SIX(%rip), %xmm0
    movsd %xmm0, %xmm10           # r3

    # weighted right
    movsd %xmm11, %xmm0
    mulsd PT1(%rip), %xmm0        # w1
    movsd %xmm0, %xmm1            # den = w1
    mulsd %xmm7, %xmm0            # num = w1*r1

    movsd %xmm12, %xmm7
    mulsd PT6(%rip), %xmm7        # w2
    addsd %xmm7, %xmm1
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm0

    movsd %xmm9, %xmm8
    mulsd PT3(%rip), %xmm8        # w3
    addsd %xmm8, %xmm1
    mulsd %xmm10, %xmm8
    addsd %xmm8, %xmm0

    divsd %xmm1, %xmm0            # right raw
    movsd %xmm0, %xmm7            # right

    # l1 = (-s0 + 5 s1 + 2 s2)/6
    movsd %xmm3, %xmm0
    mulsd FIVE(%rip), %xmm0
    movsd %xmm4, %xmm1
    mulsd TWO(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
    divsd SIX(%rip), %xmm0
    movsd %xmm0, %xmm8            # l1

    # l2 = (2 s1 + 5 s2 - s3)/6
    movsd %xmm3, %xmm0
    mulsd TWO(%rip), %xmm0
    movsd %xmm4, %xmm1
    mulsd FIVE(%rip), %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm5, %xmm0
    divsd SIX(%rip), %xmm0
    movsd %xmm0, %xmm10           # l2

    # l3 = (11 s2 - 7 s3 + 2 s4)/6
    movsd %xmm4, %xmm0
    mulsd ELEVEN(%rip), %xmm0
    movsd %xmm5, %xmm1
    mulsd SEVEN(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    mulsd TWO(%rip), %xmm1
    addsd %xmm1, %xmm0
    divsd SIX(%rip), %xmm0
    movsd %xmm0, %xmm6            # l3

    # weighted left
    movsd %xmm11, %xmm5
    mulsd PT3(%rip), %xmm5        # lw1
    movsd %xmm5, %xmm3
    mulsd %xmm8, %xmm5
    movsd %xmm5, %xmm2

    movsd %xmm12, %xmm5
    mulsd PT6(%rip), %xmm5        # lw2
    addsd %xmm5, %xmm3
    mulsd %xmm10, %xmm5
    addsd %xmm5, %xmm2

    movsd %xmm9, %xmm5
    mulsd PT1(%rip), %xmm5        # lw3
    addsd %xmm5, %xmm3
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm2

    divsd %xmm3, %xmm2            # left raw

    # mix with flat
    movsd ONE(%rip), %xmm5
    subsd %xmm13, %xmm5           # 1-f

    movsd %xmm7, %xmm3
    mulsd %xmm13, %xmm3
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3
    movsd %xmm3, %xmm7             # mixed right

    mulsd %xmm13, %xmm2
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm2             # mixed left

    # condition: (right-s2)*(s2-left) <= 0 -> both = s2
    movsd %xmm7, %xmm6
    subsd %xmm4, %xmm6
    movsd %xmm4, %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm5, %xmm6

    ucomisd ZERO(%rip), %xmm6
    jbe .Lsetequal
    jmp .Lstore
.Lsetequal:
    movsd %xmm4, %xmm7
    movsd %xmm4, %xmm2
.Lstore:
    movsd %xmm2, (%rcx,%r10)
    movsd %xmm7, (%r8,%r10)

    add $8, %r10
    jmp .Linner
.Linner_done:

    movsd (%rcx), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, (%rcx)

    movsd (%r8), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, (%r8)

    movsd 32(%rcx), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 32(%rcx)

    movsd 32(%r8), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, 32(%r8)

    add $56, %rsi
    add $56, %rcx
    add $56, %r8
    add $8, %rdx
    inc %r9
    jmp .Louter
.Lend:
    ret
    .size spark_weno, .-spark_weno
