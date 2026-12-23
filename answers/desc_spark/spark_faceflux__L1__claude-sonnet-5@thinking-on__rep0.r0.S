# spark_faceflux: x86-64 SysV AT&T-syntax implementation
# GNU as, SSE2 only.

        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
c_one:      .double 1.0
c_zero:     .double 0.0
c_085:      .double 0.85
c_075:      .double 0.75
c_010:      .double 0.10
c_050:      .double 0.50
c_eps_d2:   .double 1e-99
c_eps_tau:  .double 1e-36
c_thir12:   .double 1.0833333333333333
c_quarter:  .double 0.25
c_sixth:    .double 0.16666666666666666
c_two:      .double 2.0
c_three:    .double 3.0
c_four:     .double 4.0
c_five:     .double 5.0
c_seven:    .double 7.0
c_eleven:   .double 11.0
c_dr1:      .double 0.1
c_dr2:      .double 0.6
c_dr3:      .double 0.3
c_dl1:      .double 0.3
c_dl2:      .double 0.6
c_dl3:      .double 0.1

# ---------------------------------------------------------------------
# macros
# ---------------------------------------------------------------------

.macro LOADQ dst, isrc, v
        movq \isrc, %r9
        imulq $56, %r9
        addq %r15, %r9
        movsd (224+8*\v)(%r9), \dst
.endm

.macro LOADQV dst, isrc, vreg
        movq \isrc, %r9
        imulq $56, %r9
        addq %r15, %r9
        addq $224, %r9
        movsd (%r9,\vreg,8), \dst
.endm

.macro LOADBUF dst, base, cidx, k
        movq \cidx, %r9
        addq $1, %r9
        imulq $56, %r9
        addq \base, %r9
        movsd (8*\k)(%r9), \dst
.endm

.macro STOREBUF src, base, cidx, k
        movq \cidx, %r9
        addq $1, %r9
        imulq $56, %r9
        addq \base, %r9
        movsd \src, (8*\k)(%r9)
.endm

.macro STOREBUFV src, base, cidx, kreg
        movq \cidx, %r9
        addq $1, %r9
        imulq $56, %r9
        addq \base, %r9
        movsd \src, (%r9,\kreg,8)
.endm

.macro LOADSHOCK dst, cidx
        movq \cidx, %r9
        addq $1, %r9
        movq (%r12,%r9,8), \dst
.endm

.macro TINYCHECK off, tinyreg, flagreg
        movsd \off(%rbp), %xmm0
        pxor %xmm1, %xmm1
        comisd %xmm1, %xmm0
        jbe 1f
        comisd \tinyreg, %xmm0
        jae 1f
        movq $1, \flagreg
1:
.endm

.macro COPY5 dstoff, srcoff
        movsd \srcoff(%rbp), %xmm0
        movsd %xmm0, \dstoff(%rbp)
        movsd (\srcoff+8)(%rbp), %xmm0
        movsd %xmm0, (\dstoff+8)(%rbp)
        movsd (\srcoff+16)(%rbp), %xmm0
        movsd %xmm0, (\dstoff+16)(%rbp)
        movsd (\srcoff+24)(%rbp), %xmm0
        movsd %xmm0, (\dstoff+24)(%rbp)
        movsd (\srcoff+32)(%rbp), %xmm0
        movsd %xmm0, (\dstoff+32)(%rbp)
.endm

.macro HLLMID idx, flbase, frbase, ulbase, urbase, fbase
        movsd (\flbase+8*\idx)(%rbp), %xmm0
        mulsd %xmm8, %xmm0
        movsd (\frbase+8*\idx)(%rbp), %xmm1
        mulsd %xmm9, %xmm1
        subsd %xmm1, %xmm0
        movsd (\urbase+8*\idx)(%rbp), %xmm1
        subsd (\ulbase+8*\idx)(%rbp), %xmm1
        mulsd %xmm12, %xmm1
        addsd %xmm1, %xmm0
        divsd %xmm11, %xmm0
        movsd %xmm0, (\fbase+8*\idx)(%rbp)
.endm

.macro HLLCFIN idx, fkbase, ukbase, fbase
        movsd (-168+8*\idx)(%rbp), %xmm0
        subsd (\ukbase+8*\idx)(%rbp), %xmm0
        mulsd %xmm8, %xmm0
        addsd (\fkbase+8*\idx)(%rbp), %xmm0
        movsd %xmm0, (\fbase+8*\idx)(%rbp)
.endm

.macro FLUXFIN idx
        movsd (-88+8*\idx)(%rbp), %xmm0
        subsd (-48+8*\idx)(%rbp), %xmm0
        mulsd %xmm9, %xmm0
        addsd (-128+8*\idx)(%rbp), %xmm0
        movsd %xmm0, (8*\idx)(%rax)
.endm

# ---------------------------------------------------------------------
# function
# ---------------------------------------------------------------------
        .text
        .globl spark_faceflux
        .type spark_faceflux,@function
spark_faceflux:
        pushq %rbp
        pushq %rbx
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        movq %rsp, %rbp

        movq %rdi, %rbx          # n
        movq %rsi, %r15          # q
        movq %rdx, %r12          # shock
        movq %rcx, %rdi          # hybrid -> rdi
        movq %r8, %rsi           # flux -> rsi

        subq $568, %rsp

        movq %rdi, -568(%rbp)    # hybrid
        movsd %xmm0, -560(%rbp)  # tiny
        movsd %xmm1, -552(%rbp)  # smalldens
        movsd %xmm2, -544(%rbp)  # smallpres
        movsd %xmm3, -536(%rbp)  # cvisc
        movq %rsi, -8(%rbp)      # flux ptr

        movq %rbx, %rax
        addq $2, %rax
        imulq $56, %rax
        movq %rax, %r10
        addq %rax, %rax
        addq $15, %rax
        andq $-16, %rax
        subq %rax, %rsp
        movq %rsp, %r13          # left_buf
        leaq (%r13,%r10), %r14   # right_buf

        # ================= step 1 + 2 : flatten + WENO reconstruction =================
        movq $-1, %r10           # c = -1
step12_loop:
        cmpq %rbx, %r10
        jg step12_done

        movsd c_one(%rip), %xmm0   # m = 1.0
        leaq -1(%r10), %r11        # j = c-1
j_loop:
        movq %r11, %rax
        subq %r10, %rax
        cmpq $1, %rax
        jg j_loop_done

        leaq 1(%r11), %rax
        LOADQ %xmm1, %rax, 4
        leaq -1(%r11), %rax
        LOADQ %xmm2, %rax, 4
        subsd %xmm2, %xmm1
        movupd abs_mask(%rip), %xmm3
        andpd %xmm3, %xmm1          # d1

        leaq 2(%r11), %rax
        LOADQ %xmm2, %rax, 4
        leaq -2(%r11), %rax
        LOADQ %xmm4, %rax, 4
        subsd %xmm4, %xmm2
        andpd %xmm3, %xmm2          # d2

        movsd c_eps_d2(%rip), %xmm4
        maxsd %xmm4, %xmm2
        movsd %xmm1, %xmm5
        divsd %xmm2, %xmm5          # beta

        LOADQ %xmm6, %r11, 5
        LOADQ %xmm7, %r11, 4
        mulsd %xmm7, %xmm6
        movsd %xmm1, %xmm8
        divsd %xmm6, %xmm8          # z

        movsd c_085(%rip), %xmm9
        subsd %xmm5, %xmm9
        movsd c_010(%rip), %xmm10
        divsd %xmm10, %xmm9
        movsd c_one(%rip), %xmm10
        minsd %xmm10, %xmm9
        movsd c_zero(%rip), %xmm10
        maxsd %xmm10, %xmm9         # g base

        leaq 1(%r11), %rax
        LOADQ %xmm10, %rax, 1
        leaq -1(%r11), %rax
        LOADQ %xmm11, %rax, 1
        comisd %xmm11, %xmm10
        jb cond_true
        movsd c_one(%rip), %xmm9
        jmp cond_done
cond_true:
        movsd c_075(%rip), %xmm12
        subsd %xmm8, %xmm12
        movsd c_050(%rip), %xmm13
        divsd %xmm13, %xmm12
        movsd c_one(%rip), %xmm13
        minsd %xmm13, %xmm12
        maxsd %xmm12, %xmm9
cond_done:
        minsd %xmm9, %xmm0

        incq %r11
        jmp j_loop
j_loop_done:
        movsd %xmm0, -528(%rbp)     # flat[c]

        xorq %r8, %r8
k_loop:
        cmpq $6, %r8
        jg k_loop_done

        leaq -2(%r10), %rax
        LOADQV %xmm0, %rax, %r8
        leaq -1(%r10), %rax
        LOADQV %xmm1, %rax, %r8
        LOADQV %xmm2, %r10, %r8
        leaq 1(%r10), %rax
        LOADQV %xmm3, %rax, %r8
        leaq 2(%r10), %rax
        LOADQV %xmm4, %rax, %r8

        movsd %xmm1, %xmm6
        addsd %xmm1, %xmm6
        movsd %xmm0, %xmm5
        subsd %xmm6, %xmm5
        addsd %xmm2, %xmm5
        movsd %xmm1, %xmm6
        mulsd c_four(%rip), %xmm6
        movsd %xmm0, %xmm7
        subsd %xmm6, %xmm7
        movsd %xmm2, %xmm6
        mulsd c_three(%rip), %xmm6
        addsd %xmm6, %xmm7
        mulsd %xmm5, %xmm5
        mulsd %xmm7, %xmm7
        movsd c_thir12(%rip), %xmm6
        mulsd %xmm5, %xmm6
        movsd c_quarter(%rip), %xmm8
        mulsd %xmm7, %xmm8
        addsd %xmm8, %xmm6
        movsd %xmm6, %xmm9          # b1

        movsd %xmm2, %xmm6
        addsd %xmm2, %xmm6
        movsd %xmm1, %xmm5
        subsd %xmm6, %xmm5
        addsd %xmm3, %xmm5
        movsd %xmm1, %xmm7
        subsd %xmm3, %xmm7
        mulsd %xmm5, %xmm5
        mulsd %xmm7, %xmm7
        movsd c_thir12(%rip), %xmm6
        mulsd %xmm5, %xmm6
        movsd c_quarter(%rip), %xmm8
        mulsd %xmm7, %xmm8
        addsd %xmm8, %xmm6
        movsd %xmm6, %xmm10         # b2

        movsd %xmm3, %xmm6
        addsd %xmm3, %xmm6
        movsd %xmm2, %xmm5
        subsd %xmm6, %xmm5
        addsd %xmm4, %xmm5
        movsd %xmm2, %xmm7
        mulsd c_three(%rip), %xmm7
        movsd %xmm3, %xmm6
        mulsd c_four(%rip), %xmm6
        subsd %xmm6, %xmm7
        addsd %xmm4, %xmm7
        mulsd %xmm5, %xmm5
        mulsd %xmm7, %xmm7
        movsd c_thir12(%rip), %xmm6
        mulsd %xmm5, %xmm6
        movsd c_quarter(%rip), %xmm8
        mulsd %xmm7, %xmm8
        addsd %xmm8, %xmm6
        movsd %xmm6, %xmm11         # b3

        movsd %xmm9, %xmm12
        subsd %xmm11, %xmm12
        movupd abs_mask(%rip), %xmm13
        andpd %xmm13, %xmm12        # tau

        movsd c_eps_tau(%rip), %xmm8
        movsd %xmm9, %xmm5
        addsd %xmm8, %xmm5
        movsd %xmm12, %xmm6
        divsd %xmm5, %xmm6
        movsd c_one(%rip), %xmm5
        addsd %xmm6, %xmm5
        movsd %xmm5, %xmm9          # c1

        movsd %xmm10, %xmm5
        addsd %xmm8, %xmm5
        movsd %xmm12, %xmm6
        divsd %xmm5, %xmm6
        movsd c_one(%rip), %xmm5
        addsd %xmm6, %xmm5
        movsd %xmm5, %xmm10         # c2

        movsd %xmm11, %xmm5
        addsd %xmm8, %xmm5
        movsd %xmm12, %xmm6
        divsd %xmm5, %xmm6
        movsd c_one(%rip), %xmm5
        addsd %xmm6, %xmm5
        movsd %xmm5, %xmm11         # c3

        movsd c_dr1(%rip), %xmm5
        mulsd %xmm9, %xmm5
        movsd c_dr2(%rip), %xmm6
        mulsd %xmm10, %xmm6
        movsd c_dr3(%rip), %xmm7
        mulsd %xmm11, %xmm7
        movsd %xmm5, %xmm12
        addsd %xmm6, %xmm12
        addsd %xmm7, %xmm12
        divsd %xmm12, %xmm5
        divsd %xmm12, %xmm6
        divsd %xmm12, %xmm7         # w1,w2,w3

        movsd %xmm0, %xmm13
        mulsd c_two(%rip), %xmm13
        movsd %xmm1, %xmm14
        mulsd c_seven(%rip), %xmm14
        subsd %xmm14, %xmm13
        movsd %xmm2, %xmm14
        mulsd c_eleven(%rip), %xmm14
        addsd %xmm14, %xmm13
        mulsd %xmm5, %xmm13
        mulsd c_sixth(%rip), %xmm13
        movsd %xmm13, %xmm15        # r_acc

        movsd c_zero(%rip), %xmm14
        subsd %xmm1, %xmm14
        movsd %xmm2, %xmm13
        mulsd c_five(%rip), %xmm13
        addsd %xmm13, %xmm14
        movsd %xmm3, %xmm13
        mulsd c_two(%rip), %xmm13
        addsd %xmm13, %xmm14
        mulsd %xmm6, %xmm14
        mulsd c_sixth(%rip), %xmm14
        addsd %xmm14, %xmm15

        movsd %xmm2, %xmm13
        mulsd c_two(%rip), %xmm13
        movsd %xmm3, %xmm14
        mulsd c_five(%rip), %xmm14
        addsd %xmm14, %xmm13
        subsd %xmm4, %xmm13
        mulsd %xmm7, %xmm13
        mulsd c_sixth(%rip), %xmm13
        addsd %xmm13, %xmm15        # r final

        movsd c_dl1(%rip), %xmm5
        mulsd %xmm9, %xmm5
        movsd c_dl2(%rip), %xmm6
        mulsd %xmm10, %xmm6
        movsd c_dl3(%rip), %xmm7
        mulsd %xmm11, %xmm7
        movsd %xmm5, %xmm12
        addsd %xmm6, %xmm12
        addsd %xmm7, %xmm12
        divsd %xmm12, %xmm5
        divsd %xmm12, %xmm6
        divsd %xmm12, %xmm7         # w1l,w2l,w3l

        movsd c_zero(%rip), %xmm13
        subsd %xmm0, %xmm13
        movsd %xmm1, %xmm14
        mulsd c_five(%rip), %xmm14
        addsd %xmm14, %xmm13
        movsd %xmm2, %xmm14
        mulsd c_two(%rip), %xmm14
        addsd %xmm14, %xmm13
        mulsd %xmm5, %xmm13
        mulsd c_sixth(%rip), %xmm13
        movsd %xmm13, %xmm12        # l_acc

        movsd %xmm1, %xmm13
        mulsd c_two(%rip), %xmm13
        movsd %xmm2, %xmm14
        mulsd c_five(%rip), %xmm14
        addsd %xmm14, %xmm13
        subsd %xmm3, %xmm13
        mulsd %xmm6, %xmm13
        mulsd c_sixth(%rip), %xmm13
        addsd %xmm13, %xmm12

        movsd %xmm2, %xmm13
        mulsd c_eleven(%rip), %xmm13
        movsd %xmm3, %xmm14
        mulsd c_seven(%rip), %xmm14
        subsd %xmm14, %xmm13
        movsd %xmm4, %xmm14
        mulsd c_two(%rip), %xmm14
        addsd %xmm14, %xmm13
        mulsd %xmm7, %xmm13
        mulsd c_sixth(%rip), %xmm13
        addsd %xmm13, %xmm12        # l final

        movsd -528(%rbp), %xmm13    # flat
        movsd c_one(%rip), %xmm14
        subsd %xmm13, %xmm14
        mulsd %xmm13, %xmm15
        movsd %xmm2, %xmm5
        mulsd %xmm14, %xmm5
        addsd %xmm5, %xmm15

        mulsd %xmm13, %xmm12
        movsd %xmm2, %xmm5
        mulsd %xmm14, %xmm5
        addsd %xmm5, %xmm12

        movsd %xmm15, %xmm6
        subsd %xmm2, %xmm6
        movsd %xmm2, %xmm7
        subsd %xmm12, %xmm7
        mulsd %xmm7, %xmm6
        pxor %xmm8, %xmm8
        comisd %xmm8, %xmm6
        ja k_store
        movsd %xmm2, %xmm15
        movsd %xmm2, %xmm12
k_store:
        STOREBUFV %xmm15, %r14, %r10, %r8
        STOREBUFV %xmm12, %r13, %r10, %r8

        incq %r8
        jmp k_loop
k_loop_done:

        LOADBUF %xmm0, %r14, %r10, 0
        movsd -552(%rbp), %xmm1
        maxsd %xmm1, %xmm0
        STOREBUF %xmm0, %r14, %r10, 0

        LOADBUF %xmm0, %r14, %r10, 4
        movsd -544(%rbp), %xmm1
        maxsd %xmm1, %xmm0
        STOREBUF %xmm0, %r14, %r10, 4

        LOADBUF %xmm0, %r13, %r10, 0
        movsd -552(%rbp), %xmm1
        maxsd %xmm1, %xmm0
        STOREBUF %xmm0, %r13, %r10, 0

        LOADBUF %xmm0, %r13, %r10, 4
        movsd -544(%rbp), %xmm1
        maxsd %xmm1, %xmm0
        STOREBUF %xmm0, %r13, %r10, 4

        incq %r10
        jmp step12_loop
step12_done:

        # ================= step 3 + 4 : Riemann flux + viscosity =================
        movq -8(%rbp), %rsi         # flux ptr
        movq $0, %r10               # f
face_loop:
        cmpq %rbx, %r10
        jg face_loop_done

        leaq -1(%r10), %rax
        LOADBUF %xmm0, %r14, %rax, 0
        movsd %xmm0, -520(%rbp)
        LOADBUF %xmm0, %r14, %rax, 1
        movsd %xmm0, -512(%rbp)
        LOADBUF %xmm0, %r14, %rax, 2
        movsd %xmm0, -504(%rbp)
        LOADBUF %xmm0, %r14, %rax, 3
        movsd %xmm0, -496(%rbp)
        LOADBUF %xmm0, %r14, %rax, 4
        movsd %xmm0, -488(%rbp)
        LOADBUF %xmm0, %r14, %rax, 5
        movsd %xmm0, -480(%rbp)
        LOADBUF %xmm0, %r14, %rax, 6
        movsd %xmm0, -472(%rbp)

        LOADBUF %xmm0, %r13, %r10, 0
        movsd %xmm0, -464(%rbp)
        LOADBUF %xmm0, %r13, %r10, 1
        movsd %xmm0, -456(%rbp)
        LOADBUF %xmm0, %r13, %r10, 2
        movsd %xmm0, -448(%rbp)
        LOADBUF %xmm0, %r13, %r10, 3
        movsd %xmm0, -440(%rbp)
        LOADBUF %xmm0, %r13, %r10, 4
        movsd %xmm0, -432(%rbp)
        LOADBUF %xmm0, %r13, %r10, 5
        movsd %xmm0, -424(%rbp)
        LOADBUF %xmm0, %r13, %r10, 6
        movsd %xmm0, -416(%rbp)

        movsd -560(%rbp), %xmm9     # tiny
        xorq %rcx, %rcx
        TINYCHECK -520, %xmm9, %rcx
        TINYCHECK -464, %xmm9, %rcx
        TINYCHECK -488, %xmm9, %rcx
        TINYCHECK -432, %xmm9, %rcx

        cmpq $1, %rcx
        je zero_flux
        jmp compute_full
zero_flux:
        pxor %xmm0, %xmm0
        movsd %xmm0, -128(%rbp)
        movsd %xmm0, -120(%rbp)
        movsd %xmm0, -112(%rbp)
        movsd %xmm0, -104(%rbp)
        movsd %xmm0, -96(%rbp)
        jmp after_riemann

compute_full:
        movsd -480(%rbp), %xmm0
        mulsd -488(%rbp), %xmm0
        divsd -520(%rbp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, -408(%rbp)     # c_L

        movsd -424(%rbp), %xmm0
        mulsd -432(%rbp), %xmm0
        divsd -464(%rbp), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, -400(%rbp)     # c_R

        movsd -512(%rbp), %xmm0
        subsd -408(%rbp), %xmm0
        movsd -456(%rbp), %xmm1
        subsd -400(%rbp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, -392(%rbp)     # SL

        movsd -512(%rbp), %xmm0
        addsd -408(%rbp), %xmm0
        movsd -456(%rbp), %xmm1
        addsd -400(%rbp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, -384(%rbp)     # SR

        movsd -512(%rbp), %xmm0
        mulsd %xmm0, %xmm0
        movsd -504(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd -496(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd -520(%rbp), %xmm0
        mulsd c_050(%rip), %xmm0
        addsd -472(%rbp), %xmm0
        movsd %xmm0, -376(%rbp)     # E_L

        movsd -456(%rbp), %xmm0
        mulsd %xmm0, %xmm0
        movsd -448(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd -440(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd -464(%rbp), %xmm0
        mulsd c_050(%rip), %xmm0
        addsd -416(%rbp), %xmm0
        movsd %xmm0, -368(%rbp)     # E_R

        movsd -520(%rbp), %xmm0
        movsd %xmm0, -360(%rbp)
        movsd -520(%rbp), %xmm0
        mulsd -512(%rbp), %xmm0
        movsd %xmm0, -352(%rbp)
        movsd -520(%rbp), %xmm0
        mulsd -504(%rbp), %xmm0
        movsd %xmm0, -344(%rbp)
        movsd -520(%rbp), %xmm0
        mulsd -496(%rbp), %xmm0
        movsd %xmm0, -336(%rbp)
        movsd -376(%rbp), %xmm0
        movsd %xmm0, -328(%rbp)

        movsd -464(%rbp), %xmm0
        movsd %xmm0, -320(%rbp)
        movsd -464(%rbp), %xmm0
        mulsd -456(%rbp), %xmm0
        movsd %xmm0, -312(%rbp)
        movsd -464(%rbp), %xmm0
        mulsd -448(%rbp), %xmm0
        movsd %xmm0, -304(%rbp)
        movsd -464(%rbp), %xmm0
        mulsd -440(%rbp), %xmm0
        movsd %xmm0, -296(%rbp)
        movsd -368(%rbp), %xmm0
        movsd %xmm0, -288(%rbp)

        movsd -352(%rbp), %xmm0
        movsd %xmm0, -280(%rbp)
        movsd %xmm0, %xmm1
        mulsd -512(%rbp), %xmm1
        addsd -488(%rbp), %xmm1
        movsd %xmm1, -272(%rbp)
        movsd -352(%rbp), %xmm0
        mulsd -504(%rbp), %xmm0
        movsd %xmm0, -264(%rbp)
        movsd -352(%rbp), %xmm0
        mulsd -496(%rbp), %xmm0
        movsd %xmm0, -256(%rbp)
        movsd -376(%rbp), %xmm0
        addsd -488(%rbp), %xmm0
        mulsd -512(%rbp), %xmm0
        movsd %xmm0, -248(%rbp)

        movsd -312(%rbp), %xmm0
        movsd %xmm0, -240(%rbp)
        movsd %xmm0, %xmm1
        mulsd -456(%rbp), %xmm1
        addsd -432(%rbp), %xmm1
        movsd %xmm1, -232(%rbp)
        movsd -312(%rbp), %xmm0
        mulsd -448(%rbp), %xmm0
        movsd %xmm0, -224(%rbp)
        movsd -312(%rbp), %xmm0
        mulsd -440(%rbp), %xmm0
        movsd %xmm0, -216(%rbp)
        movsd -368(%rbp), %xmm0
        addsd -432(%rbp), %xmm0
        mulsd -456(%rbp), %xmm0
        movsd %xmm0, -208(%rbp)

        movq -568(%rbp), %rax
        testq %rax, %rax
        jz nonhybrid_branch
        leaq -1(%r10), %rdx
        LOADSHOCK %rcx, %rdx
        LOADSHOCK %rax, %r10
        orq %rax, %rcx
        testq %rcx, %rcx
        jnz hybrid_branch
        jmp nonhybrid_branch

hybrid_branch:
        movsd -392(%rbp), %xmm0
        pxor %xmm1, %xmm1
        comisd %xmm1, %xmm0
        ja hb_SLpos
        movsd -384(%rbp), %xmm0
        comisd %xmm1, %xmm0
        jb hb_SRneg
        jmp hb_middle
hb_SLpos:
        COPY5 -128, -280
        jmp after_riemann
hb_SRneg:
        COPY5 -128, -240
        jmp after_riemann
hb_middle:
        movsd -384(%rbp), %xmm8
        movsd -392(%rbp), %xmm9
        movsd %xmm8, %xmm10
        subsd %xmm9, %xmm10
        movsd %xmm10, %xmm11
        movsd %xmm8, %xmm12
        mulsd %xmm9, %xmm12
        HLLMID 0, -280, -240, -360, -320, -128
        HLLMID 1, -280, -240, -360, -320, -128
        HLLMID 2, -280, -240, -360, -320, -128
        HLLMID 3, -280, -240, -360, -320, -128
        HLLMID 4, -280, -240, -360, -320, -128
        jmp after_riemann

nonhybrid_branch:
        movsd -392(%rbp), %xmm0
        pxor %xmm1, %xmm1
        comisd %xmm1, %xmm0
        jae nb_SLge0
        jmp nb_hllc
nb_SLge0:
        COPY5 -128, -280
        jmp after_riemann
nb_hllc:
        movsd -384(%rbp), %xmm0
        subsd -456(%rbp), %xmm0
        movsd %xmm0, %xmm10
        movsd -464(%rbp), %xmm1
        mulsd -456(%rbp), %xmm1
        mulsd %xmm10, %xmm1

        movsd -392(%rbp), %xmm2
        subsd -512(%rbp), %xmm2
        movsd %xmm2, %xmm11
        movsd -520(%rbp), %xmm3
        mulsd -512(%rbp), %xmm3
        mulsd %xmm11, %xmm3

        subsd %xmm3, %xmm1
        addsd -488(%rbp), %xmm1
        subsd -432(%rbp), %xmm1

        movsd -464(%rbp), %xmm4
        mulsd %xmm10, %xmm4
        movsd -520(%rbp), %xmm5
        mulsd %xmm11, %xmm5
        subsd %xmm5, %xmm4

        divsd %xmm4, %xmm1
        movsd %xmm1, -200(%rbp)     # qs

        movsd -520(%rbp), %xmm0
        mulsd %xmm11, %xmm0
        movsd -200(%rbp), %xmm2
        subsd -512(%rbp), %xmm2
        mulsd %xmm2, %xmm0
        addsd -488(%rbp), %xmm0
        movsd %xmm0, -192(%rbp)     # ps

        movsd -200(%rbp), %xmm0
        pxor %xmm1, %xmm1
        comisd %xmm1, %xmm0
        jae nb_use_L
        movsd -384(%rbp), %xmm0
        comisd %xmm1, %xmm0
        jae nb_use_R
        COPY5 -128, -240
        jmp after_riemann

nb_use_L:
        movsd -392(%rbp), %xmm8     # S = SL
        movsd -200(%rbp), %xmm9     # qs
        movsd %xmm8, %xmm10
        subsd %xmm9, %xmm10         # d
        movsd %xmm8, %xmm0
        subsd -512(%rbp), %xmm0
        mulsd -520(%rbp), %xmm0
        divsd %xmm10, %xmm0
        movsd %xmm0, -168(%rbp)
        movsd %xmm0, %xmm1
        mulsd %xmm9, %xmm1
        movsd %xmm1, -160(%rbp)
        movsd %xmm0, %xmm1
        mulsd -504(%rbp), %xmm1
        movsd %xmm1, -152(%rbp)
        movsd %xmm0, %xmm1
        mulsd -496(%rbp), %xmm1
        movsd %xmm1, -144(%rbp)
        movsd -376(%rbp), %xmm1
        movsd %xmm8, %xmm2
        subsd -512(%rbp), %xmm2
        mulsd %xmm2, %xmm1
        movsd -192(%rbp), %xmm2
        mulsd %xmm9, %xmm2
        addsd %xmm2, %xmm1
        movsd -488(%rbp), %xmm2
        mulsd -512(%rbp), %xmm2
        subsd %xmm2, %xmm1
        divsd %xmm10, %xmm1
        movsd %xmm1, -136(%rbp)

        HLLCFIN 0, -280, -360, -128
        HLLCFIN 1, -280, -360, -128
        HLLCFIN 2, -280, -360, -128
        HLLCFIN 3, -280, -360, -128
        HLLCFIN 4, -280, -360, -128
        jmp after_riemann

nb_use_R:
        movsd -384(%rbp), %xmm8     # S = SR
        movsd -200(%rbp), %xmm9
        movsd %xmm8, %xmm10
        subsd %xmm9, %xmm10
        movsd %xmm8, %xmm0
        subsd -456(%rbp), %xmm0
        mulsd -464(%rbp), %xmm0
        divsd %xmm10, %xmm0
        movsd %xmm0, -168(%rbp)
        movsd %xmm0, %xmm1
        mulsd %xmm9, %xmm1
        movsd %xmm1, -160(%rbp)
        movsd %xmm0, %xmm1
        mulsd -448(%rbp), %xmm1
        movsd %xmm1, -152(%rbp)
        movsd %xmm0, %xmm1
        mulsd -440(%rbp), %xmm1
        movsd %xmm1, -144(%rbp)
        movsd -368(%rbp), %xmm1
        movsd %xmm8, %xmm2
        subsd -456(%rbp), %xmm2
        mulsd %xmm2, %xmm1
        movsd -192(%rbp), %xmm2
        mulsd %xmm9, %xmm2
        addsd %xmm2, %xmm1
        movsd -432(%rbp), %xmm2
        mulsd -456(%rbp), %xmm2
        subsd %xmm2, %xmm1
        divsd %xmm10, %xmm1
        movsd %xmm1, -136(%rbp)

        HLLCFIN 0, -240, -320, -128
        HLLCFIN 1, -240, -320, -128
        HLLCFIN 2, -240, -320, -128
        HLLCFIN 3, -240, -320, -128
        HLLCFIN 4, -240, -320, -128
        jmp after_riemann

after_riemann:
        leaq -1(%r10), %rax
        LOADQ %xmm0, %rax, 0
        movsd %xmm0, -520(%rbp)     # rho_A
        LOADQ %xmm0, %rax, 1
        movsd %xmm0, -512(%rbp)     # u_A
        LOADQ %xmm0, %rax, 2
        movsd %xmm0, -504(%rbp)     # v_A
        LOADQ %xmm0, %rax, 3
        movsd %xmm0, -496(%rbp)     # w_A
        LOADQ %xmm0, %rax, 6
        movsd %xmm0, -472(%rbp)     # re_A

        LOADQ %xmm0, %r10, 0
        movsd %xmm0, -464(%rbp)     # rho_B
        LOADQ %xmm0, %r10, 1
        movsd %xmm0, -456(%rbp)     # u_B
        LOADQ %xmm0, %r10, 2
        movsd %xmm0, -448(%rbp)     # v_B
        LOADQ %xmm0, %r10, 3
        movsd %xmm0, -440(%rbp)     # w_B
        LOADQ %xmm0, %r10, 6
        movsd %xmm0, -416(%rbp)     # re_B

        movsd -456(%rbp), %xmm0
        subsd -512(%rbp), %xmm0
        pxor %xmm1, %xmm1
        subsd %xmm0, %xmm1
        pxor %xmm0, %xmm0
        maxsd %xmm1, %xmm0
        mulsd -536(%rbp), %xmm0
        movsd %xmm0, -392(%rbp)     # nu

        movsd -520(%rbp), %xmm0
        movsd %xmm0, -88(%rbp)
        movsd -520(%rbp), %xmm0
        mulsd -512(%rbp), %xmm0
        movsd %xmm0, -80(%rbp)
        movsd -520(%rbp), %xmm0
        mulsd -504(%rbp), %xmm0
        movsd %xmm0, -72(%rbp)
        movsd -520(%rbp), %xmm0
        mulsd -496(%rbp), %xmm0
        movsd %xmm0, -64(%rbp)
        movsd -512(%rbp), %xmm0
        mulsd %xmm0, %xmm0
        movsd -504(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd -496(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd -520(%rbp), %xmm0
        mulsd c_050(%rip), %xmm0
        addsd -472(%rbp), %xmm0
        movsd %xmm0, -56(%rbp)

        movsd -464(%rbp), %xmm0
        movsd %xmm0, -48(%rbp)
        movsd -464(%rbp), %xmm0
        mulsd -456(%rbp), %xmm0
        movsd %xmm0, -40(%rbp)
        movsd -464(%rbp), %xmm0
        mulsd -448(%rbp), %xmm0
        movsd %xmm0, -32(%rbp)
        movsd -464(%rbp), %xmm0
        mulsd -440(%rbp), %xmm0
        movsd %xmm0, -24(%rbp)
        movsd -456(%rbp), %xmm0
        mulsd %xmm0, %xmm0
        movsd -448(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd -440(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd -464(%rbp), %xmm0
        mulsd c_050(%rip), %xmm0
        addsd -416(%rbp), %xmm0
        movsd %xmm0, -16(%rbp)

        movsd -392(%rbp), %xmm9    # nu
        movq %r10, %rax
        imulq $40, %rax
        addq %rsi, %rax
        FLUXFIN 0
        FLUXFIN 1
        FLUXFIN 2
        FLUXFIN 3
        FLUXFIN 4

        incq %r10
        jmp face_loop
face_loop_done:

        movq %rbp, %rsp
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        popq %rbp
        ret
        .size spark_faceflux, .-spark_faceflux
