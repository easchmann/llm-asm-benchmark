        .text
        .globl  spark_weno
        .type   spark_weno, @function
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
# rcx = qm, r8 = qp
spark_weno:
        movapd  %xmm0, %xmm14           # smalldens
        movapd  %xmm1, %xmm15           # smallpres
        leaq    112(%rsi), %r9          # &q of cell 0
        xorl    %eax, %eax              # byte offset of element (i,v)
        xorl    %r10d, %r10d            # cell index i
        testq   %rdi, %rdi
        jle     .Ldone

.Lcell:
        movl    $7, %r11d
.Lvar:
        movsd   -112(%r9,%rax), %xmm2   # a = q_{i-2}
        movsd   -56(%r9,%rax), %xmm3    # b = q_{i-1}
        movsd   (%r9,%rax), %xmm4       # c = q_i
        movsd   56(%r9,%rax), %xmm5     # d = q_{i+1}
        movsd   112(%r9,%rax), %xmm6    # e = q_{i+2}

        # beta1 -> xmm7
        movapd  %xmm3, %xmm8
        addsd   %xmm3, %xmm8            # 2b
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7            # a-2b+c
        mulsd   %xmm7, %xmm7
        mulsd   C1312(%rip), %xmm7
        movsd   C4(%rip), %xmm8
        mulsd   %xmm3, %xmm8            # 4b
        movsd   C3(%rip), %xmm9
        mulsd   %xmm4, %xmm9            # 3c
        movapd  %xmm2, %xmm10
        subsd   %xmm8, %xmm10
        addsd   %xmm9, %xmm10           # a-4b+3c
        mulsd   %xmm10, %xmm10
        mulsd   C14(%rip), %xmm10
        addsd   %xmm10, %xmm7

        # beta2 -> xmm8
        movapd  %xmm4, %xmm9
        addsd   %xmm4, %xmm9            # 2c
        movapd  %xmm3, %xmm8
        subsd   %xmm9, %xmm8
        addsd   %xmm5, %xmm8            # b-2c+d
        mulsd   %xmm8, %xmm8
        mulsd   C1312(%rip), %xmm8
        movapd  %xmm3, %xmm10
        subsd   %xmm5, %xmm10           # b-d
        mulsd   %xmm10, %xmm10
        mulsd   C14(%rip), %xmm10
        addsd   %xmm10, %xmm8

        # beta3 -> xmm9
        movapd  %xmm5, %xmm10
        addsd   %xmm5, %xmm10           # 2d
        movapd  %xmm4, %xmm9
        subsd   %xmm10, %xmm9
        addsd   %xmm6, %xmm9            # c-2d+e
        mulsd   %xmm9, %xmm9
        mulsd   C1312(%rip), %xmm9
        movsd   C4(%rip), %xmm10
        mulsd   %xmm5, %xmm10           # 4d
        movsd   C3(%rip), %xmm11
        mulsd   %xmm4, %xmm11           # 3c
        subsd   %xmm10, %xmm11
        addsd   %xmm6, %xmm11           # 3c-4d+e
        mulsd   %xmm11, %xmm11
        mulsd   C14(%rip), %xmm11
        addsd   %xmm11, %xmm9

        # tau5 -> xmm10
        movapd  %xmm7, %xmm10
        subsd   %xmm9, %xmm10
        andpd   ABSMASK(%rip), %xmm10

        # r_k = 1 + tau5/(beta_k+eps)
        addsd   EPS(%rip), %xmm7
        movapd  %xmm10, %xmm11
        divsd   %xmm7, %xmm11
        addsd   ONE(%rip), %xmm11
        movapd  %xmm11, %xmm7           # r1

        addsd   EPS(%rip), %xmm8
        movapd  %xmm10, %xmm11
        divsd   %xmm8, %xmm11
        addsd   ONE(%rip), %xmm11
        movapd  %xmm11, %xmm8           # r2

        addsd   EPS(%rip), %xmm9
        movapd  %xmm10, %xmm11
        divsd   %xmm9, %xmm11
        addsd   ONE(%rip), %xmm11
        movapd  %xmm11, %xmm9           # r3

        # ---- right face (plus) ----
        movsd   C01(%rip), %xmm10
        mulsd   %xmm7, %xmm10           # 0.1 r1
        movsd   C06(%rip), %xmm11
        mulsd   %xmm8, %xmm11           # 0.6 r2
        movsd   C03(%rip), %xmm12
        mulsd   %xmm9, %xmm12           # 0.3 r3

        # P1 = a/3 - 7b/6 + 11c/6
        movsd   C13(%rip), %xmm13
        mulsd   %xmm2, %xmm13
        movsd   C76(%rip), %xmm0
        mulsd   %xmm3, %xmm0
        subsd   %xmm0, %xmm13
        movsd   C116(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm13
        movapd  %xmm13, %xmm1
        mulsd   %xmm10, %xmm1

        # P2 = -b/6 + 5c/6 + d/3
        movsd   C56(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        movsd   C16(%rip), %xmm0
        mulsd   %xmm3, %xmm0
        subsd   %xmm0, %xmm13
        movsd   C13(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   %xmm0, %xmm13
        mulsd   %xmm11, %xmm13
        addsd   %xmm13, %xmm1

        # P3 = c/3 + 5d/6 - e/6
        movsd   C13(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        movsd   C56(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   %xmm0, %xmm13
        movsd   C16(%rip), %xmm0
        mulsd   %xmm6, %xmm0
        subsd   %xmm0, %xmm13
        mulsd   %xmm12, %xmm13
        addsd   %xmm13, %xmm1

        addsd   %xmm11, %xmm10
        addsd   %xmm12, %xmm10
        divsd   %xmm10, %xmm1
        movapd  %xmm1, %xmm10           # weighted sum plus

        # ---- left face (minus) ----
        mulsd   C03(%rip), %xmm7        # 0.3 r1
        mulsd   C01(%rip), %xmm9        # 0.1 r3   (xmm11 = 0.6 r2)

        # M1 = -a/6 + 5b/6 + c/3
        movsd   C56(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        movsd   C16(%rip), %xmm0
        mulsd   %xmm2, %xmm0
        subsd   %xmm0, %xmm13
        movsd   C13(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm13
        movapd  %xmm13, %xmm1
        mulsd   %xmm7, %xmm1

        # M2 = b/3 + 5c/6 - d/6
        movsd   C13(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        movsd   C56(%rip), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm13
        movsd   C16(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        subsd   %xmm0, %xmm13
        mulsd   %xmm11, %xmm13
        addsd   %xmm13, %xmm1

        # M3 = 11c/6 - 7d/6 + e/3
        movsd   C116(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        movsd   C76(%rip), %xmm0
        mulsd   %xmm5, %xmm0
        subsd   %xmm0, %xmm13
        movsd   C13(%rip), %xmm0
        mulsd   %xmm6, %xmm0
        addsd   %xmm0, %xmm13
        mulsd   %xmm9, %xmm13
        addsd   %xmm13, %xmm1

        addsd   %xmm11, %xmm7
        addsd   %xmm9, %xmm7
        divsd   %xmm7, %xmm1            # weighted sum minus

        # ---- flattening ----
        movsd   (%rdx,%r10,8), %xmm2    # f
        movsd   ONE(%rip), %xmm3
        subsd   %xmm2, %xmm3
        mulsd   %xmm4, %xmm3            # (1-f) c
        mulsd   %xmm2, %xmm10
        addsd   %xmm3, %xmm10           # u+
        mulsd   %xmm2, %xmm1
        addsd   %xmm3, %xmm1            # u-

        # ---- extremum check ----
        movapd  %xmm10, %xmm5
        subsd   %xmm4, %xmm5
        movapd  %xmm4, %xmm6
        subsd   %xmm1, %xmm6
        mulsd   %xmm6, %xmm5
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm5
        jp      .Lkeep
        ja      .Lkeep
        movapd  %xmm4, %xmm10
        movapd  %xmm4, %xmm1
.Lkeep:
        movsd   %xmm10, (%r8,%rax)      # qp
        movsd   %xmm1, (%rcx,%rax)      # qm

        addq    $8, %rax
        decl    %r11d
        jnz     .Lvar

        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lcell

        # ---- floors on density and pressure ----
        xorl    %eax, %eax
        movq    %rdi, %r10
.Lclamp:
        movsd   (%rcx,%rax), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, (%rcx,%rax)
        movsd   32(%rcx,%rax), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%rcx,%rax)
        movsd   (%r8,%rax), %xmm0
        maxsd   %xmm14, %xmm0
        movsd   %xmm0, (%r8,%rax)
        movsd   32(%r8,%rax), %xmm0
        maxsd   %xmm15, %xmm0
        movsd   %xmm0, 32(%r8,%rax)
        addq    $56, %rax
        decq    %r10
        jnz     .Lclamp

.Ldone:
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
ABSMASK:
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .align  8
ONE:    .quad   0x3FF0000000000000      # 1.0
C3:     .quad   0x4008000000000000      # 3.0
C4:     .quad   0x4010000000000000      # 4.0
C14:    .quad   0x3FD0000000000000      # 0.25
C1312:  .quad   0x3FF1555555555555      # 13/12
C13:    .quad   0x3FD5555555555555      # 1/3
C16:    .quad   0x3FC5555555555555      # 1/6
C56:    .quad   0x3FEAAAAAAAAAAAAB      # 5/6
C76:    .quad   0x3FF2AAAAAAAAAAAB      # 7/6
C116:   .quad   0x3FFD555555555555      # 11/6
C01:    .quad   0x3FB999999999999A      # 0.1
C03:    .quad   0x3FD3333333333333      # 0.3
C06:    .quad   0x3FE3333333333333      # 0.6
EPS:    .double 1.0e-36

        .section .note.GNU-stack,"",@progbits
