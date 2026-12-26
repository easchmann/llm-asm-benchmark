# ni_faceflux.S
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)
#
# SysV AMD64 calling convention:
#   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
#   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc

        .section .rodata
        .align 16
.LC_abs: .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .align 8
.LC0:    .double 0.0
.LC1:    .double 1.0
.LC2:    .double 2.0
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC5:    .double 5.0
.LC7:    .double 7.0
.LC11:   .double 11.0
.LC1_6:  .double 0.16666666666666666
.LC13_12:.double 1.0833333333333333
.LC025:  .double 0.25
.LCeps:  .double 1.0e-36
.LC085:  .double 0.85
.LC10:   .double 10.0
.LC075:  .double 0.75
.LC05:   .double 0.5
.LC1e99: .double 1.0e-99
.LC01:   .double 0.1
.LC06:   .double 0.6
.LC03:   .double 0.3

        .text
        .globl ni_faceflux
        .type ni_faceflux, @function
ni_faceflux:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15

        mov %rdi, %r15         # n
        mov %rsi, %r12         # q
        mov %rdx, %r13         # shock
        mov %rcx, %r14         # hybrid
        mov %r8,  %rbx         # flux

        movapd %xmm0, %xmm13   # tiny
        movapd %xmm1, %xmm14   # smalldens
        movapd %xmm2, %xmm15   # smallpres
        movapd %xmm3, %xmm12   # cvisc

        # allocate stack: cnt*120 bytes (flat+left+right arrays) + 512 scratch
        lea 2(%r15), %rax
        imul $120, %rax, %rax
        add $512, %rax
        add $15, %rax
        and $-16, %rax
        sub %rax, %rsp

        mov %rsp, %r9           # flat_arr
        lea 2(%r15), %rax
        shl $3, %rax
        lea (%r9,%rax,1), %r10  # left_arr

        lea 2(%r15), %rax
        imul $56, %rax, %rax
        lea (%r10,%rax,1), %r11 # right_arr

        lea 2(%r15), %rax
        imul $56, %rax, %rax
        lea (%r11,%rax,1), %rbp # scratch buffer

        #################### LOOP 1: flattening coefficient ####################
        xor %rcx, %rcx
        lea 2(%r15), %r8        # cnt = n+2
.L1_top:
        cmp %r8, %rcx
        jge .L1_end

        lea 2(%rcx), %rax
        imul $56, %rax, %rax
        add %r12, %rax
        mov %rax, %rdx            # basePtr for cell c

        movsd 88(%rdx), %xmm0      # p(c+1)
        movsd -24(%rdx), %xmm1     # p(c-1)
        subsd %xmm1, %xmm0
        andpd .LC_abs(%rip), %xmm0 # d1

        movsd 144(%rdx), %xmm2     # p(c+2)
        movsd -80(%rdx), %xmm3     # p(c-2)
        subsd %xmm3, %xmm2
        andpd .LC_abs(%rip), %xmm2 # d2

        movsd .LC1e99(%rip), %xmm4
        maxsd %xmm2, %xmm4          # max(d2,1e-99)
        movsd %xmm0, %xmm5
        divsd %xmm4, %xmm5          # b

        movsd 40(%rdx), %xmm6       # gamma(c)
        movsd 32(%rdx), %xmm7       # p(c)
        mulsd %xmm7, %xmm6
        movsd %xmm0, %xmm8
        divsd %xmm6, %xmm8          # z

        movsd .LC085(%rip), %xmm9
        subsd %xmm5, %xmm9
        mulsd .LC10(%rip), %xmm9
        minsd .LC1(%rip), %xmm9
        maxsd .LC0(%rip), %xmm9      # a

        movsd .LC1(%rip), %xmm10     # g default = 1

        movsd 64(%rdx), %xmm11       # u(c+1)
        movsd 8(%rdx), %xmm0          # u(c)
        comisd %xmm0, %xmm11
        jae .L1_skip_g

        movsd .LC075(%rip), %xmm1
        subsd %xmm8, %xmm1
        mulsd .LC2(%rip), %xmm1
        minsd .LC1(%rip), %xmm1
        maxsd .LC0(%rip), %xmm1
        maxsd %xmm9, %xmm1
        movsd %xmm1, %xmm10
.L1_skip_g:
        minsd .LC1(%rip), %xmm10
        movsd %xmm10, (%r9,%rcx,8)

        inc %rcx
        jmp .L1_top
.L1_end:

        #################### LOOP 2: face state reconstruction ####################
        xor %rcx, %rcx
.L2_top:
        cmp %r8, %rcx
        jge .L2_end

        lea 2(%rcx), %rax
        imul $56, %rax, %rax
        add %r12, %rax
        mov %rax, %rdx               # basePtr

        movsd (%r9,%rcx,8), %xmm0
        movsd %xmm0, 192(%rbp)        # flat
        movsd .LC1(%rip), %xmm1
        subsd %xmm0, %xmm1
        movsd %xmm1, 200(%rbp)        # 1-flat

        xor %rsi, %rsi
.L2k_top:
        cmp $7, %rsi
        jge .L2k_end

        mov %rsi, %rax
        shl $3, %rax

        movsd -112(%rdx,%rax,1), %xmm0
        movsd %xmm0, 0(%rbp)
        movsd -56(%rdx,%rax,1), %xmm0
        movsd %xmm0, 8(%rbp)
        movsd (%rdx,%rax,1), %xmm0
        movsd %xmm0, 16(%rbp)
        movsd 56(%rdx,%rax,1), %xmm0
        movsd %xmm0, 24(%rbp)
        movsd 112(%rdx,%rax,1), %xmm0
        movsd %xmm0, 32(%rbp)

        # R1 = (2*s0 - 7*s1 + 11*s2)/6
        movsd 0(%rbp), %xmm0
        mulsd .LC2(%rip), %xmm0
        movsd 8(%rbp), %xmm1
        mulsd .LC7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd 16(%rbp), %xmm1
        mulsd .LC11(%rip), %xmm1
        addsd %xmm1, %xmm0
        mulsd .LC1_6(%rip), %xmm0
        movsd %xmm0, 40(%rbp)

        # R2 = (5*s2+2*s3-s1)/6
        movsd 16(%rbp), %xmm0
        mulsd .LC5(%rip), %xmm0
        movsd 24(%rbp), %xmm1
        mulsd .LC2(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd 8(%rbp), %xmm1
        subsd %xmm1, %xmm0
        mulsd .LC1_6(%rip), %xmm0
        movsd %xmm0, 48(%rbp)

        # R3 = (2*s2+5*s3-s4)/6
        movsd 16(%rbp), %xmm0
        mulsd .LC2(%rip), %xmm0
        movsd 24(%rbp), %xmm1
        mulsd .LC5(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd 32(%rbp), %xmm1
        subsd %xmm1, %xmm0
        mulsd .LC1_6(%rip), %xmm0
        movsd %xmm0, 56(%rbp)

        # L1 = (5*s1+2*s2-s0)/6
        movsd 8(%rbp), %xmm0
        mulsd .LC5(%rip), %xmm0
        movsd 16(%rbp), %xmm1
        mulsd .LC2(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd 0(%rbp), %xmm1
        subsd %xmm1, %xmm0
        mulsd .LC1_6(%rip), %xmm0
        movsd %xmm0, 64(%rbp)

        # L2 = (2*s1+5*s2-s3)/6
        movsd 8(%rbp), %xmm0
        mulsd .LC2(%rip), %xmm0
        movsd 16(%rbp), %xmm1
        mulsd .LC5(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%rbp), %xmm1
        subsd %xmm1, %xmm0
        mulsd .LC1_6(%rip), %xmm0
        movsd %xmm0, 72(%rbp)

        # L3 = (11*s2-7*s3+2*s4)/6
        movsd 16(%rbp), %xmm0
        mulsd .LC11(%rip), %xmm0
        movsd 24(%rbp), %xmm1
        mulsd .LC7(%rip), %xmm1
        subsd %xmm1, %xmm0
        movsd 32(%rbp), %xmm1
        mulsd .LC2(%rip), %xmm1
        addsd %xmm1, %xmm0
        mulsd .LC1_6(%rip), %xmm0
        movsd %xmm0, 80(%rbp)

        # b1
        movsd 0(%rbp), %xmm0
        movsd 8(%rbp), %xmm1
        mulsd .LC2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd 16(%rbp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd .LC13_12(%rip), %xmm0

        movsd 0(%rbp), %xmm1
        movsd 8(%rbp), %xmm2
        mulsd .LC4(%rip), %xmm2
        subsd %xmm2, %xmm1
        movsd 16(%rbp), %xmm2
        mulsd .LC3(%rip), %xmm2
        addsd %xmm2, %xmm1
        mulsd %xmm1, %xmm1
        mulsd .LC025(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 88(%rbp)

        # b2
        movsd 8(%rbp), %xmm0
        movsd 16(%rbp), %xmm1
        mulsd .LC2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd 24(%rbp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd .LC13_12(%rip), %xmm0

        movsd 8(%rbp), %xmm1
        subsd 24(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        mulsd .LC025(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 96(%rbp)

        # b3
        movsd 16(%rbp), %xmm0
        movsd 24(%rbp), %xmm1
        mulsd .LC2(%rip), %xmm1
        subsd %xmm1, %xmm0
        addsd 32(%rbp), %xmm0
        mulsd %xmm0, %xmm0
        mulsd .LC13_12(%rip), %xmm0

        movsd 16(%rbp), %xmm1
        mulsd .LC3(%rip), %xmm1
        movsd 24(%rbp), %xmm2
        mulsd .LC4(%rip), %xmm2
        subsd %xmm2, %xmm1
        addsd 32(%rbp), %xmm1
        mulsd %xmm1, %xmm1
        mulsd .LC025(%rip), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 104(%rbp)

        # tau = |b1-b3|
        movsd 88(%rbp), %xmm0
        subsd 104(%rbp), %xmm0
        andpd .LC_abs(%rip), %xmm0
        movsd %xmm0, 112(%rbp)

        # c1,c2,c3
        movsd 88(%rbp), %xmm0
        addsd .LCeps(%rip), %xmm0
        movsd 112(%rbp), %xmm1
        divsd %xmm0, %xmm1
        addsd .LC1(%rip), %xmm1
        movsd %xmm1, 120(%rbp)

        movsd 96(%rbp), %xmm0
        addsd .LCeps(%rip), %xmm0
        movsd 112(%rbp), %xmm1
        divsd %xmm0, %xmm1
        addsd .LC1(%rip), %xmm1
        movsd %xmm1, 128(%rbp)

        movsd 104(%rbp), %xmm0
        addsd .LCeps(%rip), %xmm0
        movsd 112(%rbp), %xmm1
        divsd %xmm0, %xmm1
        addsd .LC1(%rip), %xmm1
        movsd %xmm1, 136(%rbp)

        # right weights -> rval
        movsd 120(%rbp), %xmm0
        mulsd .LC01(%rip), %xmm0
        movsd %xmm0, 144(%rbp)
        movsd 128(%rbp), %xmm1
        mulsd .LC06(%rip), %xmm1
        movsd %xmm1, 152(%rbp)
        movsd 136(%rbp), %xmm2
        mulsd .LC03(%rip), %xmm2
        movsd %xmm2, 160(%rbp)
        movsd %xmm0, %xmm3
        addsd %xmm1, %xmm3
        addsd %xmm2, %xmm3
        movsd %xmm3, 168(%rbp)

        movsd 144(%rbp), %xmm0
        mulsd 40(%rbp), %xmm0
        movsd 152(%rbp), %xmm1
        mulsd 48(%rbp), %xmm1
        addsd %xmm1, %xmm0
        movsd 160(%rbp), %xmm1
        mulsd 56(%rbp), %xmm1
        addsd %xmm1, %xmm0
        divsd 168(%rbp), %xmm0
        movsd %xmm0, 184(%rbp)        # rval

        # left weights -> lval
        movsd 120(%rbp), %xmm0
        mulsd .LC03(%rip), %xmm0
        movsd %xmm0, 144(%rbp)
        movsd 128(%rbp), %xmm1
        mulsd .LC06(%rip), %xmm1
        movsd %xmm1, 152(%rbp)
        movsd 136(%rbp), %xmm2
        mulsd .LC01(%rip), %xmm2
        movsd %xmm2, 160(%rbp)
        movsd %xmm0, %xmm3
        addsd %xmm1, %xmm3
        addsd %xmm2, %xmm3
        movsd %xmm3, 168(%rbp)

        movsd 144(%rbp), %xmm0
        mulsd 64(%rbp), %xmm0
        movsd 152(%rbp), %xmm1
        mulsd 72(%rbp), %xmm1
        addsd %xmm1, %xmm0
        movsd 160(%rbp), %xmm1
        mulsd 80(%rbp), %xmm1
        addsd %xmm1, %xmm0
        divsd 168(%rbp), %xmm0
        movsd %xmm0, 176(%rbp)        # lval

        # blend with flat
        movsd 192(%rbp), %xmm0
        mulsd 176(%rbp), %xmm0
        movsd 200(%rbp), %xmm1
        mulsd 16(%rbp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 176(%rbp)

        movsd 192(%rbp), %xmm0
        mulsd 184(%rbp), %xmm0
        movsd 200(%rbp), %xmm1
        mulsd 16(%rbp), %xmm1
        addsd %xmm1, %xmm0
        movsd %xmm0, 184(%rbp)

        # monotonicity reset
        movsd 184(%rbp), %xmm0
        subsd 16(%rbp), %xmm0
        movsd 16(%rbp), %xmm1
        subsd 176(%rbp), %xmm1
        mulsd %xmm1, %xmm0
        comisd .LC0(%rip), %xmm0
        ja .L2_skip_reset
        movsd 16(%rbp), %xmm2
        movsd %xmm2, 176(%rbp)
        movsd %xmm2, 184(%rbp)
.L2_skip_reset:

        mov %rcx, %rax
        imul $7, %rax, %rax
        add %rsi, %rax
        shl $3, %rax
        movsd 176(%rbp), %xmm2
        movsd %xmm2, (%r10,%rax,1)
        movsd 184(%rbp), %xmm3
        movsd %xmm3, (%r11,%rax,1)

        inc %rsi
        jmp .L2k_top
.L2k_end:

        mov %rcx, %rax
        imul $56, %rax, %rax
        movsd (%r10,%rax,1), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, (%r10,%rax,1)
        movsd 32(%r10,%rax,1), %xmm0
        maxsd %xmm15, %xmm0
        movsd %xmm0, 32(%r10,%rax,1)

        movsd (%r11,%rax,1), %xmm0
        maxsd %xmm14, %xmm0
        movsd %xmm0, (%r11,%rax,1)
        movsd 32(%r11,%rax,1), %xmm0
        maxsd %xmm15, %xmm0
        movsd %xmm0, 32(%r11,%rax,1)

        inc %rcx
        jmp .L2_top
.L2_end:

        #################### LOOP 3: Riemann flux + viscosity ####################
        xor %rcx, %rcx
        lea 1(%r15), %r8        # n+1

.L3_top:
        cmp %r8, %rcx
        jge .L3_end

        mov %rcx, %rax
        imul $56, %rax, %rax
        lea (%r11,%rax,1), %rdx     # Lbase = right_arr[f]

        mov %rcx, %rax
        inc %rax
        imul $56, %rax, %rax
        lea (%r10,%rax,1), %rsi     # Rbase = left_arr[f+1]

        movsd (%rdx), %xmm0
        movsd (%rsi), %xmm1
        minsd %xmm1, %xmm0
        movsd 32(%rdx), %xmm1
        minsd %xmm1, %xmm0
        movsd 32(%rsi), %xmm1
        minsd %xmm1, %xmm0

        comisd %xmm13, %xmm0
        jae .L3_not_tiny

        pxor %xmm1, %xmm1
        movsd %xmm1, 160(%rbp)
        movsd %xmm1, 168(%rbp)
        movsd %xmm1, 176(%rbp)
        movsd %xmm1, 184(%rbp)
        movsd %xmm1, 192(%rbp)
        jmp .L3_after_riemann

.L3_not_tiny:
        movsd 40(%rdx), %xmm0
        mulsd 32(%rdx), %xmm0
        divsd (%rdx), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, 280(%rbp)       # cL

        movsd 40(%rsi), %xmm0
        mulsd 32(%rsi), %xmm0
        divsd (%rsi), %xmm0
        sqrtsd %xmm0, %xmm0
        movsd %xmm0, 288(%rbp)       # cR

        movsd 8(%rdx), %xmm0
        subsd 280(%rbp), %xmm0
        movsd 8(%rsi), %xmm1
        subsd 288(%rbp), %xmm1
        minsd %xmm1, %xmm0
        movsd %xmm0, 296(%rbp)       # SL

        movsd 8(%rdx), %xmm0
        addsd 280(%rbp), %xmm0
        movsd 8(%rsi), %xmm1
        addsd 288(%rbp), %xmm1
        maxsd %xmm1, %xmm0
        movsd %xmm0, 304(%rbp)       # SR

        # U_L
        movsd (%rdx), %xmm0
        movsd %xmm0, 80(%rbp)
        movsd (%rdx), %xmm1
        mulsd 8(%rdx), %xmm1
        movsd %xmm1, 88(%rbp)
        movsd (%rdx), %xmm1
        mulsd 16(%rdx), %xmm1
        movsd %xmm1, 96(%rbp)
        movsd (%rdx), %xmm1
        mulsd 24(%rdx), %xmm1
        movsd %xmm1, 104(%rbp)

        movsd 8(%rdx), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%rdx), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%rdx), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd .LC05(%rip), %xmm0
        mulsd (%rdx), %xmm0
        addsd 48(%rdx), %xmm0
        movsd %xmm0, 112(%rbp)       # UL4

        # U_R
        movsd (%rsi), %xmm0
        movsd %xmm0, 120(%rbp)
        movsd (%rsi), %xmm1
        mulsd 8(%rsi), %xmm1
        movsd %xmm1, 128(%rbp)
        movsd (%rsi), %xmm1
        mulsd 16(%rsi), %xmm1
        movsd %xmm1, 136(%rbp)
        movsd (%rsi), %xmm1
        mulsd 24(%rsi), %xmm1
        movsd %xmm1, 144(%rbp)

        movsd 8(%rsi), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%rsi), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%rsi), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd .LC05(%rip), %xmm0
        mulsd (%rsi), %xmm0
        addsd 48(%rsi), %xmm0
        movsd %xmm0, 152(%rbp)       # UR4

        # F_L
        movsd 8(%rdx), %xmm2
        movsd 80(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 0(%rbp)
        movsd 88(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        addsd 32(%rdx), %xmm0
        movsd %xmm0, 8(%rbp)
        movsd 96(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 16(%rbp)
        movsd 104(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 24(%rbp)
        movsd 112(%rbp), %xmm0
        addsd 32(%rdx), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 32(%rbp)

        # F_R
        movsd 8(%rsi), %xmm2
        movsd 120(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 40(%rbp)
        movsd 128(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        addsd 32(%rsi), %xmm0
        movsd %xmm0, 48(%rbp)
        movsd 136(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 56(%rbp)
        movsd 144(%rbp), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 64(%rbp)
        movsd 152(%rbp), %xmm0
        addsd 32(%rsi), %xmm0
        mulsd %xmm2, %xmm0
        movsd %xmm0, 72(%rbp)

        test %r14, %r14
        jz .L3_do_normal
        mov (%r13,%rcx,8), %r9
        mov 8(%r13,%rcx,8), %rdi
        or %rdi, %r9
        jz .L3_do_normal

.L3_do_hll:
        movsd 296(%rbp), %xmm0
        comisd .LC0(%rip), %xmm0
        ja .L3_hll_FL
        movsd 304(%rbp), %xmm1
        comisd .LC0(%rip), %xmm1
        jb .L3_hll_FR

        movsd %xmm1, %xmm2
        subsd %xmm0, %xmm2            # denom = SR-SL
        movsd %xmm1, %xmm3
        mulsd %xmm0, %xmm3            # SRSL

        mov $0, %r9
.L3_hll_loop:
        cmp $5, %r9
        jge .L3_after_riemann
        mov %r9, %rax
        shl $3, %rax
        movsd (%rbp,%rax,1), %xmm4
        mulsd %xmm1, %xmm4
        movsd 40(%rbp,%rax,1), %xmm5
        mulsd %xmm0, %xmm5
        subsd %xmm5, %xmm4
        movsd 120(%rbp,%rax,1), %xmm5
        subsd 80(%rbp,%rax,1), %xmm5
        mulsd %xmm3, %xmm5
        addsd %xmm5, %xmm4
        divsd %xmm2, %xmm4
        movsd %xmm4, 160(%rbp,%rax,1)
        inc %r9
        jmp .L3_hll_loop

.L3_hll_FL:
        mov $0, %r9
.L3_hll_FL_loop:
        cmp $5, %r9
        jge .L3_after_riemann
        mov %r9, %rax
        shl $3, %rax
        movsd (%rbp,%rax,1), %xmm4
        movsd %xmm4, 160(%rbp,%rax,1)
        inc %r9
        jmp .L3_hll_FL_loop

.L3_hll_FR:
        mov $0, %r9
.L3_hll_FR_loop:
        cmp $5, %r9
        jge .L3_after_riemann
        mov %r9, %rax
        shl $3, %rax
        movsd 40(%rbp,%rax,1), %xmm4
        movsd %xmm4, 160(%rbp,%rax,1)
        inc %r9
        jmp .L3_hll_FR_loop

.L3_do_normal:
        movsd 296(%rbp), %xmm0
        comisd .LC0(%rip), %xmm0
        jae .L3_hll_FL
        movsd 304(%rbp), %xmm1
        comisd .LC0(%rip), %xmm1
        jb .L3_hll_FR

        movsd 296(%rbp), %xmm0
        subsd 8(%rdx), %xmm0
        mulsd (%rdx), %xmm0
        movsd %xmm0, 312(%rbp)        # lm

        movsd 304(%rbp), %xmm1
        subsd 8(%rsi), %xmm1
        mulsd (%rsi), %xmm1
        movsd %xmm1, 320(%rbp)        # rm

        movsd %xmm1, %xmm2
        mulsd 8(%rsi), %xmm2
        movsd %xmm0, %xmm3
        mulsd 8(%rdx), %xmm3
        subsd %xmm3, %xmm2
        addsd 32(%rdx), %xmm2
        subsd 32(%rsi), %xmm2
        movsd %xmm1, %xmm3
        subsd %xmm0, %xmm3
        divsd %xmm3, %xmm2
        movsd %xmm2, 328(%rbp)        # qs

        movsd %xmm2, %xmm3
        subsd 8(%rdx), %xmm3
        mulsd %xmm0, %xmm3
        addsd 32(%rdx), %xmm3
        movsd %xmm3, 336(%rbp)        # ps

        comisd .LC0(%rip), %xmm2
        jae .L3_hllc_L
        jmp .L3_hllc_R

.L3_hllc_L:
        mov %rdx, %r9
        movsd 296(%rbp), %xmm4
        mov $0, %rdi
        jmp .L3_hllc_common
.L3_hllc_R:
        mov %rsi, %r9
        movsd 304(%rbp), %xmm4
        mov $1, %rdi

.L3_hllc_common:
        movsd %xmm4, %xmm5
        subsd 8(%r9), %xmm5           # nk = S-u_K
        movsd %xmm4, %xmm6
        subsd %xmm2, %xmm6            # dk = S-qs

        movsd (%r9), %xmm7
        mulsd %xmm5, %xmm7
        divsd %xmm6, %xmm7            # Us0
        movsd %xmm7, %xmm8
        mulsd %xmm2, %xmm8            # Us1

        cmp $0, %rdi
        je .L3_hllc_pick_L
        lea 120(%rbp), %rax
        movsd 16(%rax), %xmm9
        movsd 24(%rax), %xmm10
        movsd 32(%rax), %xmm11
        lea 40(%rbp), %rax
        jmp .L3_hllc_after_pick
.L3_hllc_pick_L:
        lea 80(%rbp), %rax
        movsd 16(%rax), %xmm9
        movsd 24(%rax), %xmm10
        movsd 32(%rax), %xmm11
        mov %rbp, %rax
.L3_hllc_after_pick:
        mulsd %xmm5, %xmm9
        divsd %xmm6, %xmm9            # Us2
        mulsd %xmm5, %xmm10
        divsd %xmm6, %xmm10           # Us3

        movsd %xmm11, %xmm0
        mulsd %xmm5, %xmm0
        movsd 336(%rbp), %xmm1
        mulsd %xmm2, %xmm1
        addsd %xmm1, %xmm0
        movsd 32(%r9), %xmm1
        mulsd 8(%r9), %xmm1
        subsd %xmm1, %xmm0
        divsd %xmm6, %xmm0            # Us4

        movsd %xmm7, %xmm1
        subsd (%r9), %xmm1
        mulsd %xmm4, %xmm1
        addsd (%rax), %xmm1
        movsd %xmm1, 160(%rbp)        # F0

        movsd (%r9), %xmm1
        mulsd 8(%r9), %xmm1
        movsd %xmm8, %xmm3
        subsd %xmm1, %xmm3
        mulsd %xmm4, %xmm3
        addsd 8(%rax), %xmm3
        movsd %xmm3, 168(%rbp)        # F1

        movsd (%r9), %xmm1
        mulsd 16(%r9), %xmm1
        movsd %xmm9, %xmm3
        subsd %xmm1, %xmm3
        mulsd %xmm4, %xmm3
        addsd 16(%rax), %xmm3
        movsd %xmm3, 176(%rbp)        # F2

        movsd (%r9), %xmm1
        mulsd 24(%r9), %xmm1
        movsd %xmm10, %xmm3
        subsd %xmm1, %xmm3
        mulsd %xmm4, %xmm3
        addsd 24(%rax), %xmm3
        movsd %xmm3, 184(%rbp)        # F3

        movsd %xmm0, %xmm3
        subsd %xmm11, %xmm3
        mulsd %xmm4, %xmm3
        addsd 32(%rax), %xmm3
        movsd %xmm3, 192(%rbp)        # F4

        jmp .L3_after_riemann

.L3_after_riemann:
        comisd .LC0(%rip), %xmm12
        je .L3_no_visc

        mov %rcx, %rax
        add $2, %rax
        imul $56, %rax, %rax
        lea (%r12,%rax,1), %r9       # A
        lea 56(%r9), %rdi             # B

        movsd 8(%r9), %xmm0
        subsd 8(%rdi), %xmm0
        maxsd .LC0(%rip), %xmm0
        mulsd %xmm12, %xmm0
        movsd %xmm0, 344(%rbp)        # nu

        movsd (%r9), %xmm0
        movsd %xmm0, 200(%rbp)
        movsd (%r9), %xmm1
        mulsd 8(%r9), %xmm1
        movsd %xmm1, 208(%rbp)
        movsd (%r9), %xmm1
        mulsd 16(%r9), %xmm1
        movsd %xmm1, 216(%rbp)
        movsd (%r9), %xmm1
        mulsd 24(%r9), %xmm1
        movsd %xmm1, 224(%rbp)

        movsd 8(%r9), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%r9), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%r9), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd .LC05(%rip), %xmm0
        mulsd (%r9), %xmm0
        addsd 48(%r9), %xmm0
        movsd %xmm0, 232(%rbp)

        movsd (%rdi), %xmm0
        movsd %xmm0, 240(%rbp)
        movsd (%rdi), %xmm1
        mulsd 8(%rdi), %xmm1
        movsd %xmm1, 248(%rbp)
        movsd (%rdi), %xmm1
        mulsd 16(%rdi), %xmm1
        movsd %xmm1, 256(%rbp)
        movsd (%rdi), %xmm1
        mulsd 24(%rdi), %xmm1
        movsd %xmm1, 264(%rbp)

        movsd 8(%rdi), %xmm0
        mulsd %xmm0, %xmm0
        movsd 16(%rdi), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        movsd 24(%rdi), %xmm1
        mulsd %xmm1, %xmm1
        addsd %xmm1, %xmm0
        mulsd .LC05(%rip), %xmm0
        mulsd (%rdi), %xmm0
        addsd 48(%rdi), %xmm0
        movsd %xmm0, 272(%rbp)

        mov $0, %r9
.L3_visc_loop:
        cmp $5, %r9
        jge .L3_no_visc
        mov %r9, %rax
        shl $3, %rax
        movsd 200(%rbp,%rax,1), %xmm0
        subsd 240(%rbp,%rax,1), %xmm0
        mulsd 344(%rbp), %xmm0
        addsd 160(%rbp,%rax,1), %xmm0
        movsd %xmm0, 160(%rbp,%rax,1)
        inc %r9
        jmp .L3_visc_loop

.L3_no_visc:
        mov %rcx, %rax
        imul $40, %rax, %rax
        lea (%rbx,%rax,1), %r9

        movsd 160(%rbp), %xmm0
        movsd %xmm0, (%r9)
        movsd 168(%rbp), %xmm0
        movsd %xmm0, 8(%r9)
        movsd 176(%rbp), %xmm0
        movsd %xmm0, 16(%r9)
        movsd 184(%rbp), %xmm0
        movsd %xmm0, 24(%r9)
        movsd 192(%rbp), %xmm0
        movsd %xmm0, 32(%r9)

        inc %rcx
        jmp .L3_top
.L3_end:

        lea 2(%r15), %rax
        imul $120, %rax, %rax
        add $512, %rax
        add $15, %rax
        and $-16, %rax
        add %rax, %rsp

        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret
        .size ni_faceflux, .-ni_faceflux
