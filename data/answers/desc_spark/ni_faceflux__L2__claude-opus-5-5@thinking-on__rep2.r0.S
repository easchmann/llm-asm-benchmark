        .section .rodata
        .align 16
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
ETA:    .double 1e-99
EPS36:  .double 1e-36
ONE:    .double 1.0
ZERO:   .double 0.0
HALF:   .double 0.5
C085:   .quad 0x3FEB333333333333
C075:   .double 0.75
C025:   .double 0.25
C3:     .double 3.0
C4:     .double 4.0
C01:    .quad 0x3FB999999999999A
C03:    .quad 0x3FD3333333333333
C06:    .quad 0x3FE3333333333333
C13:    .quad 0x3FD5555555555555
C16:    .quad 0x3FC5555555555555
CM16:   .quad 0xBFC5555555555555
C56:    .quad 0x3FEAAAAAAAAAAAAB
C76:    .quad 0x3FF2AAAAAAAAAAAB
C116:   .quad 0x3FFD555555555555
C1312:  .quad 0x3FF1555555555555

        .text
        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $472, %rsp
        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    %rdx, %r14
        movq    %rcx, %r15
        movq    %r8, %rbx
        xorl    %ebp, %ebp
        leaq    112(%r13), %r9          # cell A = -1 for face 0

.Lface:
        xorl    %ecx, %ecx
.Lside:
        movq    %rcx, %rax
        imulq   $56, %rax
        leaq    (%r9,%rax), %r10
        leaq    48(%rsp,%rax), %r11
        # flattening
        movsd   88(%r10), %xmm0
        subsd   -24(%r10), %xmm0
        andpd   ABSMASK(%rip), %xmm0
        movsd   144(%r10), %xmm1
        subsd   -80(%r10), %xmm1
        andpd   ABSMASK(%rip), %xmm1
        maxsd   ETA(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   40(%r10), %xmm3
        mulsd   32(%r10), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4
        movsd   C085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        movsd   C085(%rip), %xmm6
        subsd   C075(%rip), %xmm6
        divsd   %xmm6, %xmm5
        minsd   ONE(%rip), %xmm5
        maxsd   ZERO(%rip), %xmm5
        movsd   ONE(%rip), %xmm15
        movsd   8(%r10), %xmm7
        comisd  64(%r10), %xmm7
        jbe     1f
        movsd   C075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   HALF(%rip), %xmm6
        minsd   ONE(%rip), %xmm6
        maxsd   %xmm5, %xmm6
        movapd  %xmm6, %xmm15
1:
        movsd   ONE(%rip), %xmm14
        subsd   %xmm15, %xmm14

        xorl    %edi, %edi
.Lvar:
        leaq    (%r10,%rdi,8), %rax
        movsd   -112(%rax), %xmm0
        movsd   -56(%rax), %xmm1
        movsd   (%rax), %xmm2
        movsd   56(%rax), %xmm3
        movsd   112(%rax), %xmm4
        # beta1
        movapd  %xmm1, %xmm8
        addsd   %xmm8, %xmm8
        movapd  %xmm0, %xmm5
        subsd   %xmm8, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   C1312(%rip), %xmm5
        movapd  %xmm1, %xmm8
        mulsd   C4(%rip), %xmm8
        movapd  %xmm0, %xmm9
        subsd   %xmm8, %xmm9
        movapd  %xmm2, %xmm10
        mulsd   C3(%rip), %xmm10
        addsd   %xmm10, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   C025(%rip), %xmm9
        addsd   %xmm9, %xmm5
        # beta2
        movapd  %xmm2, %xmm8
        addsd   %xmm8, %xmm8
        movapd  %xmm1, %xmm6
        subsd   %xmm8, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   C1312(%rip), %xmm6
        movapd  %xmm1, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   C025(%rip), %xmm9
        addsd   %xmm9, %xmm6
        # beta3
        movapd  %xmm3, %xmm8
        addsd   %xmm8, %xmm8
        movapd  %xmm2, %xmm7
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   C1312(%rip), %xmm7
        movapd  %xmm2, %xmm9
        mulsd   C3(%rip), %xmm9
        movapd  %xmm3, %xmm8
        mulsd   C4(%rip), %xmm8
        subsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   C025(%rip), %xmm9
        addsd   %xmm9, %xmm7
        # tau5
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   ABSMASK(%rip), %xmm8
        # t_k = 1 + tau5/(beta_k+eps)
        addsd   EPS36(%rip), %xmm5
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        addsd   ONE(%rip), %xmm9
        movapd  %xmm9, %xmm5
        addsd   EPS36(%rip), %xmm6
        movapd  %xmm8, %xmm9
        divsd   %xmm6, %xmm9
        addsd   ONE(%rip), %xmm9
        movapd  %xmm9, %xmm6
        addsd   EPS36(%rip), %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm7, %xmm9
        addsd   ONE(%rip), %xmm9
        movapd  %xmm9, %xmm7
        # plus weights
        movapd  %xmm5, %xmm9
        mulsd   C01(%rip), %xmm9
        movapd  %xmm6, %xmm10
        mulsd   C06(%rip), %xmm10
        movapd  %xmm7, %xmm11
        mulsd   C03(%rip), %xmm11
        movapd  %xmm9, %xmm12
        addsd   %xmm10, %xmm12
        addsd   %xmm11, %xmm12
        divsd   %xmm12, %xmm9
        divsd   %xmm12, %xmm10
        divsd   %xmm12, %xmm11
        # P1
        movapd  %xmm0, %xmm12
        mulsd   C13(%rip), %xmm12
        movapd  %xmm1, %xmm13
        mulsd   C76(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   C116(%rip), %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm9
        # P2
        movapd  %xmm1, %xmm12
        mulsd   CM16(%rip), %xmm12
        movapd  %xmm2, %xmm13
        mulsd   C56(%rip), %xmm13
        addsd   %xmm13, %xmm12
        movapd  %xmm3, %xmm13
        mulsd   C13(%rip), %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm9
        # P3
        movapd  %xmm2, %xmm12
        mulsd   C13(%rip), %xmm12
        movapd  %xmm3, %xmm13
        mulsd   C56(%rip), %xmm13
        addsd   %xmm13, %xmm12
        movapd  %xmm4, %xmm13
        mulsd   C16(%rip), %xmm13
        subsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm11
        addsd   %xmm11, %xmm9
        mulsd   %xmm15, %xmm9
        movapd  %xmm2, %xmm10
        mulsd   %xmm14, %xmm10
        addsd   %xmm10, %xmm9           # q+
        # minus weights
        mulsd   C03(%rip), %xmm5
        mulsd   C06(%rip), %xmm6
        mulsd   C01(%rip), %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8
        divsd   %xmm8, %xmm5
        divsd   %xmm8, %xmm6
        divsd   %xmm8, %xmm7
        # M1
        movapd  %xmm0, %xmm10
        mulsd   CM16(%rip), %xmm10
        movapd  %xmm1, %xmm11
        mulsd   C56(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm2, %xmm11
        mulsd   C13(%rip), %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm10, %xmm5
        # M2
        movapd  %xmm1, %xmm10
        mulsd   C13(%rip), %xmm10
        movapd  %xmm2, %xmm11
        mulsd   C56(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm3, %xmm11
        mulsd   C16(%rip), %xmm11
        subsd   %xmm11, %xmm10
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm5
        # M3
        movapd  %xmm2, %xmm10
        mulsd   C116(%rip), %xmm10
        movapd  %xmm3, %xmm11
        mulsd   C76(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movapd  %xmm4, %xmm11
        mulsd   C13(%rip), %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm10, %xmm7
        addsd   %xmm7, %xmm5
        mulsd   %xmm15, %xmm5
        movapd  %xmm2, %xmm10
        mulsd   %xmm14, %xmm10
        addsd   %xmm10, %xmm5           # q-
        # monotonicity check
        movapd  %xmm9, %xmm10
        subsd   %xmm2, %xmm10
        movapd  %xmm2, %xmm11
        subsd   %xmm5, %xmm11
        mulsd   %xmm11, %xmm10
        xorpd   %xmm11, %xmm11
        comisd  %xmm10, %xmm11
        jae     .Luseq0
        testl   %ecx, %ecx
        jnz     .Lminus
        movsd   %xmm9, (%r11,%rdi,8)
        jmp     .Lstored
.Lminus:
        movsd   %xmm5, (%r11,%rdi,8)
        jmp     .Lstored
.Luseq0:
        movsd   %xmm2, (%r11,%rdi,8)
.Lstored:
        incl    %edi
        cmpl    $7, %edi
        jl      .Lvar
        incl    %ecx
        cmpl    $2, %ecx
        jl      .Lside

        # clamp
        movsd   8(%rsp), %xmm0
        maxsd   48(%rsp), %xmm0
        movsd   %xmm0, 48(%rsp)
        movsd   8(%rsp), %xmm0
        maxsd   104(%rsp), %xmm0
        movsd   %xmm0, 104(%rsp)
        movsd   16(%rsp), %xmm0
        maxsd   80(%rsp), %xmm0
        movsd   %xmm0, 80(%rsp)
        movsd   16(%rsp), %xmm0
        maxsd   136(%rsp), %xmm0
        movsd   %xmm0, 136(%rsp)

        # tiny check
        movsd   0(%rsp), %xmm1
        xorpd   %xmm2, %xmm2
        movsd   48(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jbe     1f
        comisd  %xmm0, %xmm1
        ja      .Lzero
1:      movsd   80(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jbe     2f
        comisd  %xmm0, %xmm1
        ja      .Lzero
2:      movsd   104(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jbe     3f
        comisd  %xmm0, %xmm1
        ja      .Lzero
3:      movsd   136(%rsp), %xmm0
        comisd  %xmm2, %xmm0
        jbe     4f
        comisd  %xmm0, %xmm1
        ja      .Lzero
4:
        # U, F, c per side
        xorl    %ecx, %ecx
.LUF:
        movq    %rcx, %rax
        imulq   $56, %rax
        leaq    48(%rsp,%rax), %r10
        movq    %rcx, %rax
        imulq   $80, %rax
        leaq    160(%rsp,%rax), %r11
        movsd   0(%r10), %xmm0
        movsd   8(%r10), %xmm1
        movsd   16(%r10), %xmm2
        movsd   24(%r10), %xmm3
        movsd   32(%r10), %xmm4
        movsd   40(%r10), %xmm5
        movsd   48(%r10), %xmm6
        movapd  %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, 320(%rsp,%rcx,8)
        movapd  %xmm1, %xmm8
        mulsd   %xmm1, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   %xmm3, %xmm9
        addsd   %xmm9, %xmm8
        movsd   HALF(%rip), %xmm9
        mulsd   %xmm0, %xmm9
        mulsd   %xmm8, %xmm9
        addsd   %xmm6, %xmm9            # E
        movsd   %xmm0, 0(%r11)
        movapd  %xmm0, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 8(%r11)
        movapd  %xmm0, %xmm11
        mulsd   %xmm2, %xmm11
        movsd   %xmm11, 16(%r11)
        movapd  %xmm0, %xmm11
        mulsd   %xmm3, %xmm11
        movsd   %xmm11, 24(%r11)
        movsd   %xmm9, 32(%r11)
        movsd   %xmm10, 40(%r11)
        movapd  %xmm10, %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm4, %xmm11
        movsd   %xmm11, 48(%r11)
        movapd  %xmm10, %xmm11
        mulsd   %xmm2, %xmm11
        movsd   %xmm11, 56(%r11)
        movapd  %xmm10, %xmm11
        mulsd   %xmm3, %xmm11
        movsd   %xmm11, 64(%r11)
        movapd  %xmm9, %xmm11
        addsd   %xmm4, %xmm11
        mulsd   %xmm1, %xmm11
        movsd   %xmm11, 72(%r11)
        incl    %ecx
        cmpl    $2, %ecx
        jl      .LUF

        # wave speeds
        movsd   56(%rsp), %xmm0         # uL
        movsd   112(%rsp), %xmm1        # uR
        movapd  %xmm0, %xmm2
        subsd   320(%rsp), %xmm2
        movapd  %xmm1, %xmm3
        subsd   328(%rsp), %xmm3
        minsd   %xmm3, %xmm2            # SL
        movapd  %xmm0, %xmm4
        addsd   320(%rsp), %xmm4
        movapd  %xmm1, %xmm5
        addsd   328(%rsp), %xmm5
        maxsd   %xmm5, %xmm4            # SR

        testq   %r15, %r15
        jz      .Lhllc
        movq    (%r14,%rbp,8), %rax
        orq     8(%r14,%rbp,8), %rax
        jnz     .Lhll

.Lhllc:
        xorpd   %xmm6, %xmm6
        comisd  %xmm6, %xmm2
        jae     .LcopyFL
        movapd  %xmm2, %xmm7
        subsd   %xmm0, %xmm7            # NL
        movapd  %xmm4, %xmm8
        subsd   %xmm1, %xmm8            # NR
        movsd   248(%rsp), %xmm9
        mulsd   %xmm8, %xmm9
        movsd   168(%rsp), %xmm10
        mulsd   %xmm7, %xmm10
        subsd   %xmm10, %xmm9
        addsd   80(%rsp), %xmm9
        subsd   136(%rsp), %xmm9
        movsd   104(%rsp), %xmm10
        mulsd   %xmm8, %xmm10
        movsd   48(%rsp), %xmm11
        mulsd   %xmm7, %xmm11
        subsd   %xmm11, %xmm10
        divsd   %xmm10, %xmm9
        movapd  %xmm9, %xmm14           # q*
        movsd   48(%rsp), %xmm15
        mulsd   %xmm7, %xmm15
        movapd  %xmm14, %xmm11
        subsd   %xmm0, %xmm11
        mulsd   %xmm11, %xmm15
        addsd   80(%rsp), %xmm15        # p*
        comisd  %xmm6, %xmm14
        jb      5f
        leaq    48(%rsp), %r10
        leaq    160(%rsp), %r11
        movapd  %xmm2, %xmm12
        movapd  %xmm7, %xmm13
        jmp     .Lstar
5:
        comisd  %xmm6, %xmm4
        jb      .LcopyFR
        leaq    104(%rsp), %r10
        leaq    240(%rsp), %r11
        movapd  %xmm4, %xmm12
        movapd  %xmm8, %xmm13

.Lstar:
        movapd  %xmm12, %xmm0
        subsd   %xmm14, %xmm0           # D
        movsd   0(%r10), %xmm1
        mulsd   %xmm13, %xmm1
        divsd   %xmm0, %xmm1            # fac
        movapd  %xmm1, %xmm2
        subsd   0(%r11), %xmm2
        mulsd   %xmm12, %xmm2
        addsd   40(%r11), %xmm2
        movsd   %xmm2, 0(%rbx)
        movapd  %xmm1, %xmm2
        mulsd   %xmm14, %xmm2
        subsd   8(%r11), %xmm2
        mulsd   %xmm12, %xmm2
        addsd   48(%r11), %xmm2
        movsd   %xmm2, 8(%rbx)
        movsd   0(%r10), %xmm2
        mulsd   16(%r10), %xmm2
        mulsd   %xmm13, %xmm2
        divsd   %xmm0, %xmm2
        subsd   16(%r11), %xmm2
        mulsd   %xmm12, %xmm2
        addsd   56(%r11), %xmm2
        movsd   %xmm2, 16(%rbx)
        movsd   0(%r10), %xmm2
        mulsd   24(%r10), %xmm2
        mulsd   %xmm13, %xmm2
        divsd   %xmm0, %xmm2
        subsd   24(%r11), %xmm2
        mulsd   %xmm12, %xmm2
        addsd   64(%r11), %xmm2
        movsd   %xmm2, 24(%rbx)
        movsd   32(%r11), %xmm2
        mulsd   %xmm13, %xmm2
        movapd  %xmm15, %xmm3
        mulsd   %xmm14, %xmm3
        addsd   %xmm3, %xmm2
        movsd   32(%r10), %xmm3
        mulsd   8(%r10), %xmm3
        subsd   %xmm3, %xmm2
        divsd   %xmm0, %xmm2
        subsd   32(%r11), %xmm2
        mulsd   %xmm12, %xmm2
        addsd   72(%r11), %xmm2
        movsd   %xmm2, 32(%rbx)
        jmp     .Lvisc

.LcopyFL:
        xorl    %eax, %eax
6:      movsd   200(%rsp,%rax,8), %xmm0
        movsd   %xmm0, (%rbx,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jl      6b
        jmp     .Lvisc

.LcopyFR:
        xorl    %eax, %eax
7:      movsd   280(%rsp,%rax,8), %xmm0
        movsd   %xmm0, (%rbx,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jl      7b
        jmp     .Lvisc

.Lhll:
        xorpd   %xmm6, %xmm6
        comisd  %xmm6, %xmm2
        ja      .LcopyFL
        comisd  %xmm4, %xmm6
        ja      .LcopyFR
        movapd  %xmm4, %xmm7
        subsd   %xmm2, %xmm7            # SR-SL
        movapd  %xmm4, %xmm8
        mulsd   %xmm2, %xmm8            # SR*SL
        xorl    %eax, %eax
8:      movsd   200(%rsp,%rax,8), %xmm0
        mulsd   %xmm4, %xmm0
        movsd   280(%rsp,%rax,8), %xmm1
        mulsd   %xmm2, %xmm1
        subsd   %xmm1, %xmm0
        movsd   240(%rsp,%rax,8), %xmm3
        subsd   160(%rsp,%rax,8), %xmm3
        mulsd   %xmm8, %xmm3
        addsd   %xmm3, %xmm0
        divsd   %xmm7, %xmm0
        movsd   %xmm0, (%rbx,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jl      8b
        jmp     .Lvisc

.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rbx)
        movsd   %xmm0, 8(%rbx)
        movsd   %xmm0, 16(%rbx)
        movsd   %xmm0, 24(%rbx)
        movsd   %xmm0, 32(%rbx)

.Lvisc:
        xorl    %ecx, %ecx
9:      movq    %rcx, %rax
        imulq   $56, %rax
        leaq    (%r9,%rax), %r10
        movq    %rcx, %rax
        imulq   $40, %rax
        leaq    384(%rsp,%rax), %r11
        movsd   0(%r10), %xmm0
        movsd   8(%r10), %xmm1
        movsd   16(%r10), %xmm2
        movsd   24(%r10), %xmm3
        movsd   %xmm0, 0(%r11)
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 8(%r11)
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 16(%r11)
        movapd  %xmm0, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, 24(%r11)
        mulsd   %xmm1, %xmm1
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        movsd   HALF(%rip), %xmm4
        mulsd   %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        addsd   48(%r10), %xmm4
        movsd   %xmm4, 32(%r11)
        incl    %ecx
        cmpl    $2, %ecx
        jl      9b

        movsd   8(%r9), %xmm0
        subsd   64(%r9), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   24(%rsp), %xmm0         # nu
        xorl    %eax, %eax
10:     movsd   384(%rsp,%rax,8), %xmm1
        subsd   424(%rsp,%rax,8), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%rbx,%rax,8), %xmm1
        movsd   %xmm1, (%rbx,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jl      10b

        addq    $40, %rbx
        addq    $56, %r9
        incq    %rbp
        cmpq    %r12, %rbp
        jle     .Lface

        addq    $472, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size ni_faceflux, .-ni_faceflux
        .section .note.GNU-stack,"",@progbits
