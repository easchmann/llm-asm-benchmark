# ni_faceflux - x86-64 SysV, GNU as, AT&T syntax
# rdi=n rsi=q rdx=shock rcx=hybrid xmm0=tiny xmm1=smalldens xmm2=smallpres
# xmm3=cvisc r8=flux

        .section .rodata
        .align 16
ABSMASK: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C12:    .double 12.0
C13:    .double 13.0
QUARTER:.double 0.25
HALF:   .double 0.5
ONE:    .double 1.0
P1:     .double 0.1
P3:     .double 0.3
P6:     .double 0.6
EPS36:  .double 1e-36
E99:    .double 1e-99
C085:   .double 0.85
C010:   .double 0.10
C075:   .double 0.75

        .text

# u = cons(q)   ; uses xmm0-xmm4
.macro CONS q, u
        movsd   (\q), %xmm0
        movsd   8(\q), %xmm1
        movsd   16(\q), %xmm2
        movsd   24(\q), %xmm3
        movsd   %xmm0, (\u)
        movapd  %xmm0, %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 8(\u)
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 16(\u)
        movapd  %xmm0, %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, 24(\u)
        mulsd   %xmm1, %xmm1
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm1
        mulsd   HALF(%rip), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   48(\q), %xmm0
        movsd   %xmm0, 32(\u)
.endm

# f = phys(q,u) ; uses xmm0-xmm2
.macro PHYS q, u, f
        movsd   8(\q), %xmm1
        movsd   32(\q), %xmm2
        movsd   (\u), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, (\f)
        movsd   8(\u), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        movsd   %xmm0, 8(\f)
        movsd   16(\u), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 16(\f)
        movsd   24(\u), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 24(\f)
        movsd   32(\u), %xmm0
        addsd   %xmm2, %xmm0
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, 32(\f)
.endm

# F = f + b*(star(q,u,b,contact=xmm10,pstar=xmm11) - u), F at (%r13)
.macro STARF q, u, f, b
        movsd   8(\q), %xmm0
        movapd  \b, %xmm1
        subsd   %xmm0, %xmm1
        movapd  \b, %xmm2
        subsd   %xmm10, %xmm2
        movsd   (\q), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3
        movapd  %xmm3, %xmm4
        subsd   (\u), %xmm4
        mulsd   \b, %xmm4
        addsd   (\f), %xmm4
        movsd   %xmm4, (%r13)
        mulsd   %xmm10, %xmm3
        subsd   8(\u), %xmm3
        mulsd   \b, %xmm3
        addsd   8(\f), %xmm3
        movsd   %xmm3, 8(%r13)
        movsd   16(\u), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3
        subsd   16(\u), %xmm3
        mulsd   \b, %xmm3
        addsd   16(\f), %xmm3
        movsd   %xmm3, 16(%r13)
        movsd   24(\u), %xmm3
        mulsd   %xmm1, %xmm3
        divsd   %xmm2, %xmm3
        subsd   24(\u), %xmm3
        mulsd   \b, %xmm3
        addsd   24(\f), %xmm3
        movsd   %xmm3, 24(%r13)
        movsd   32(\u), %xmm3
        mulsd   %xmm1, %xmm3
        movapd  %xmm11, %xmm4
        mulsd   %xmm10, %xmm4
        addsd   %xmm4, %xmm3
        movsd   32(\q), %xmm4
        mulsd   %xmm0, %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm2, %xmm3
        subsd   32(\u), %xmm3
        mulsd   \b, %xmm3
        addsd   32(\f), %xmm3
        movsd   %xmm3, 32(%r13)
.endm

.macro BCOMP dst
        mulsd   %xmm6, %xmm6
        mulsd   %xmm14, %xmm6
        mulsd   %xmm7, %xmm7
        mulsd   %xmm13, %xmm7
        addsd   %xmm7, %xmm6
        movapd  %xmm6, \dst
.endm

.macro BPRIME r
        addsd   %xmm12, \r
        movapd  %xmm11, %xmm5
        divsd   \r, %xmm5
        addsd   %xmm13, %xmm5
        movapd  %xmm5, \r
.endm

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $520, %rsp

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)
        movsd   %xmm2, 16(%rsp)
        movsd   %xmm3, 24(%rsp)
        movsd   C13(%rip), %xmm4
        divsd   C12(%rip), %xmm4
        movsd   %xmm4, 40(%rsp)
        movq    %rcx, 280(%rsp)
        movq    %rdi, %r15
        movq    %rdx, %rbp
        movq    %r8, %r13
        leaq    112(%rsi), %r12          # &Q(-1,0)
        movq    $-1, %rbx

.Lloop:
        # ---------------- flattening ----------------
        movsd   88(%r12), %xmm0
        subsd   -24(%r12), %xmm0
        andpd   ABSMASK(%rip), %xmm0     # dp
        movsd   144(%r12), %xmm1
        subsd   -80(%r12), %xmm1
        andpd   ABSMASK(%rip), %xmm1
        maxsd   E99(%rip), %xmm1
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2             # b
        movsd   40(%r12), %xmm3
        mulsd   32(%r12), %xmm3
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4             # z
        movsd   C085(%rip), %xmm5
        subsd   %xmm2, %xmm5
        divsd   C010(%rip), %xmm5
        minsd   ONE(%rip), %xmm5
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5             # a
        movsd   ONE(%rip), %xmm7         # f
        movsd   8(%r12), %xmm6
        ucomisd 64(%r12), %xmm6
        jbe     .Lnoshk
        movsd   C075(%rip), %xmm6
        subsd   %xmm4, %xmm6
        divsd   HALF(%rip), %xmm6
        minsd   ONE(%rip), %xmm6
        maxsd   %xmm6, %xmm5
        movapd  %xmm5, %xmm7
.Lnoshk:
        minsd   ONE(%rip), %xmm7
        movsd   %xmm7, 32(%rsp)

        # ---------------- reconstruct ----------------
        xorl    %r11d, %r11d
.Lrv:
        movsd   -112(%r12,%r11), %xmm0
        movsd   -56(%r12,%r11), %xmm1
        movsd   (%r12,%r11), %xmm2
        movsd   56(%r12,%r11), %xmm3
        movsd   112(%r12,%r11), %xmm4
        movsd   C6(%rip), %xmm15
        # cp1
        movapd  %xmm0, %xmm5
        addsd   %xmm0, %xmm5
        movapd  %xmm1, %xmm6
        mulsd   C7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   C11(%rip), %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm15, %xmm5
        movsd   %xmm5, 216(%rsp)
        # cp2
        movapd  %xmm2, %xmm5
        mulsd   C5(%rip), %xmm5
        subsd   %xmm1, %xmm5
        movapd  %xmm3, %xmm6
        addsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm15, %xmm5
        movsd   %xmm5, 224(%rsp)
        # cp3
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   C5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm4, %xmm5
        divsd   %xmm15, %xmm5
        movsd   %xmm5, 232(%rsp)
        # cm1
        movapd  %xmm1, %xmm5
        mulsd   C5(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movapd  %xmm2, %xmm6
        addsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm15, %xmm5
        movsd   %xmm5, 240(%rsp)
        # cm2
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   C5(%rip), %xmm6
        addsd   %xmm6, %xmm5
        subsd   %xmm3, %xmm5
        divsd   %xmm15, %xmm5
        movsd   %xmm5, 248(%rsp)
        # cm3
        movapd  %xmm2, %xmm5
        mulsd   C11(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulsd   C7(%rip), %xmm6
        subsd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        addsd   %xmm4, %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm15, %xmm5
        movsd   %xmm5, 256(%rsp)

        movsd   40(%rsp), %xmm14
        movsd   QUARTER(%rip), %xmm13
        # b1
        movapd  %xmm1, %xmm5
        addsd   %xmm1, %xmm5
        movapd  %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        movapd  %xmm1, %xmm5
        mulsd   C4(%rip), %xmm5
        movapd  %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movapd  %xmm2, %xmm5
        mulsd   C3(%rip), %xmm5
        addsd   %xmm5, %xmm7
        BCOMP   %xmm8
        # b2
        movapd  %xmm2, %xmm5
        addsd   %xmm2, %xmm5
        movapd  %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6
        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        BCOMP   %xmm9
        # b3
        movapd  %xmm3, %xmm5
        addsd   %xmm3, %xmm5
        movapd  %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   C3(%rip), %xmm7
        movapd  %xmm3, %xmm5
        mulsd   C4(%rip), %xmm5
        subsd   %xmm5, %xmm7
        addsd   %xmm4, %xmm7
        BCOMP   %xmm10
        # tau
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   ABSMASK(%rip), %xmm11
        movsd   EPS36(%rip), %xmm12
        movsd   ONE(%rip), %xmm13
        BPRIME  %xmm8
        BPRIME  %xmm9
        BPRIME  %xmm10
        # up
        movapd  %xmm8, %xmm5
        mulsd   P1(%rip), %xmm5
        movapd  %xmm9, %xmm6
        mulsd   P6(%rip), %xmm6
        movapd  %xmm10, %xmm7
        mulsd   P3(%rip), %xmm7
        movapd  %xmm5, %xmm11
        addsd   %xmm6, %xmm11
        addsd   %xmm7, %xmm11
        divsd   %xmm11, %xmm5
        mulsd   216(%rsp), %xmm5
        divsd   %xmm11, %xmm6
        mulsd   224(%rsp), %xmm6
        addsd   %xmm6, %xmm5
        divsd   %xmm11, %xmm7
        mulsd   232(%rsp), %xmm7
        addsd   %xmm7, %xmm5
        # um
        movapd  %xmm8, %xmm6
        mulsd   P3(%rip), %xmm6
        movapd  %xmm9, %xmm7
        mulsd   P6(%rip), %xmm7
        movapd  %xmm10, %xmm12
        mulsd   P1(%rip), %xmm12
        movapd  %xmm6, %xmm11
        addsd   %xmm7, %xmm11
        addsd   %xmm12, %xmm11
        divsd   %xmm11, %xmm6
        mulsd   240(%rsp), %xmm6
        divsd   %xmm11, %xmm7
        mulsd   248(%rsp), %xmm7
        addsd   %xmm7, %xmm6
        divsd   %xmm11, %xmm12
        mulsd   256(%rsp), %xmm12
        addsd   %xmm12, %xmm6
        # flatten blend
        movsd   32(%rsp), %xmm7
        movapd  %xmm13, %xmm8
        subsd   %xmm7, %xmm8
        mulsd   %xmm2, %xmm8
        mulsd   %xmm7, %xmm6
        addsd   %xmm8, %xmm6
        mulsd   %xmm7, %xmm5
        addsd   %xmm8, %xmm5
        # monotonicity check
        movapd  %xmm5, %xmm9
        subsd   %xmm2, %xmm9
        movapd  %xmm2, %xmm10
        subsd   %xmm6, %xmm10
        mulsd   %xmm10, %xmm9
        xorpd   %xmm11, %xmm11
        ucomisd %xmm9, %xmm11
        jb      .Lkeep
        movapd  %xmm2, %xmm5
        movapd  %xmm2, %xmm6
.Lkeep:
        movsd   %xmm6, 104(%rsp,%r11)
        movsd   %xmm5, 160(%rsp,%r11)
        addq    $8, %r11
        cmpq    $56, %r11
        jne     .Lrv

        movsd   8(%rsp), %xmm0
        movsd   104(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 104(%rsp)
        movsd   160(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 160(%rsp)
        movsd   16(%rsp), %xmm0
        movsd   136(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 136(%rsp)
        movsd   192(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 192(%rsp)

        testq   %rbx, %rbx
        js      .Lnext

        # ---------------- hll flag ----------------
        xorl    %r14d, %r14d
        cmpq    $0, 280(%rsp)
        je      .Lhdone
        movq    (%rbp,%rbx,8), %rax
        orq     8(%rbp,%rbx,8), %rax
        setne   %r14b
.Lhdone:
        # ---------------- riemann ----------------
        leaq    48(%rsp), %rax           # L
        leaq    104(%rsp), %r9           # R
        movsd   (%rax), %xmm0
        minsd   (%r9), %xmm0
        minsd   32(%rax), %xmm0
        minsd   32(%r9), %xmm0
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero

        movsd   40(%rax), %xmm1
        mulsd   32(%rax), %xmm1
        divsd   (%rax), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   40(%r9), %xmm2
        mulsd   32(%r9), %xmm2
        divsd   (%r9), %xmm2
        sqrtsd  %xmm2, %xmm2
        movsd   8(%rax), %xmm8
        subsd   %xmm1, %xmm8
        movsd   8(%r9), %xmm3
        subsd   %xmm2, %xmm3
        minsd   %xmm3, %xmm8             # sl
        movsd   8(%rax), %xmm9
        addsd   %xmm1, %xmm9
        movsd   8(%r9), %xmm3
        addsd   %xmm2, %xmm3
        maxsd   %xmm3, %xmm9             # sr

        leaq    304(%rsp), %r10          # ul
        leaq    344(%rsp), %r11          # ur
        leaq    384(%rsp), %rcx          # fl
        leaq    424(%rsp), %rdx          # fr
        CONS    %rax, %r10
        CONS    %r9, %r11
        PHYS    %rax, %r10, %rcx
        PHYS    %r9, %r11, %rdx

        xorpd   %xmm15, %xmm15
        testl   %r14d, %r14d
        jz      .Lhllc

        ucomisd %xmm15, %xmm8
        ja      .LcopyL
        ucomisd %xmm9, %xmm15
        ja      .LcopyR
        movapd  %xmm9, %xmm10
        subsd   %xmm8, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm8, %xmm11
        .irp off, 0, 8, 16, 24, 32
        movsd   \off(%rcx), %xmm0
        mulsd   %xmm9, %xmm0
        movsd   \off(%rdx), %xmm1
        mulsd   %xmm8, %xmm1
        subsd   %xmm1, %xmm0
        movsd   \off(%r11), %xmm1
        subsd   \off(%r10), %xmm1
        mulsd   %xmm11, %xmm1
        addsd   %xmm1, %xmm0
        divsd   %xmm10, %xmm0
        movsd   %xmm0, \off(%r13)
        .endr
        jmp     .Lvisc

.Lhllc:
        ucomisd %xmm15, %xmm8
        jae     .LcopyL
        ucomisd %xmm9, %xmm15
        ja      .LcopyR
        movapd  %xmm8, %xmm12
        subsd   8(%rax), %xmm12
        mulsd   (%rax), %xmm12           # lm
        movapd  %xmm9, %xmm13
        subsd   8(%r9), %xmm13
        mulsd   (%r9), %xmm13            # rm
        movapd  %xmm13, %xmm10
        mulsd   8(%r9), %xmm10
        movapd  %xmm12, %xmm0
        mulsd   8(%rax), %xmm0
        subsd   %xmm0, %xmm10
        addsd   32(%rax), %xmm10
        subsd   32(%r9), %xmm10
        movapd  %xmm13, %xmm0
        subsd   %xmm12, %xmm0
        divsd   %xmm0, %xmm10            # contact
        movapd  %xmm10, %xmm11
        subsd   8(%rax), %xmm11
        mulsd   %xmm12, %xmm11
        addsd   32(%rax), %xmm11         # pstar
        ucomisd %xmm15, %xmm10
        jb      .LstarR
        STARF   %rax, %r10, %rcx, %xmm8
        jmp     .Lvisc
.LstarR:
        STARF   %r9, %r11, %rdx, %xmm9
        jmp     .Lvisc

.LcopyL:
        .irp off, 0, 8, 16, 24, 32
        movsd   \off(%rcx), %xmm0
        movsd   %xmm0, \off(%r13)
        .endr
        jmp     .Lvisc
.LcopyR:
        .irp off, 0, 8, 16, 24, 32
        movsd   \off(%rdx), %xmm0
        movsd   %xmm0, \off(%r13)
        .endr
        jmp     .Lvisc
.Lzero:
        xorpd   %xmm0, %xmm0
        .irp off, 0, 8, 16, 24, 32
        movsd   %xmm0, \off(%r13)
        .endr

.Lvisc:
        movsd   24(%rsp), %xmm7
        xorpd   %xmm6, %xmm6
        ucomisd %xmm6, %xmm7
        jp      .Ldovisc
        je      .Lvdone
.Ldovisc:
        movsd   -48(%r12), %xmm5
        subsd   8(%r12), %xmm5
        maxsd   %xmm6, %xmm5
        mulsd   %xmm7, %xmm5             # nu
        leaq    -56(%r12), %rax
        leaq    304(%rsp), %r10
        leaq    344(%rsp), %r11
        CONS    %rax, %r10
        CONS    %r12, %r11
        .irp off, 0, 8, 16, 24, 32
        movsd   \off(%r10), %xmm0
        subsd   \off(%r11), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   \off(%r13), %xmm0
        movsd   %xmm0, \off(%r13)
        .endr
.Lvdone:
        addq    $40, %r13

.Lnext:
        .irp off, 0, 8, 16, 24, 32, 40, 48
        movsd   160+\off(%rsp), %xmm0
        movsd   %xmm0, 48+\off(%rsp)
        .endr
        addq    $56, %r12
        incq    %rbx
        cmpq    %r15, %rbx
        jle     .Lloop

        addq    $520, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux
        .section .note.GNU-stack,"",@progbits
