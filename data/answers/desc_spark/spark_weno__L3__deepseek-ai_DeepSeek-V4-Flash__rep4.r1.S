        .text
        .globl  spark_weno
        .type   spark_weno, @function

# spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)
# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp

spark_weno:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $128, %rsp          # some stack for local temporaries

        # store scalar args
        movsd   %xmm0, 120(%rsp)    # smalldens
        movsd   %xmm1, 112(%rsp)    # smallpres

        mov     %rdi, %r9           # n
        mov     %rsi, %r10          # q
        mov     %rdx, %r11          # flat
        mov     %rcx, %r12          # qm
        mov     %r8, %r13           # qp

        xor     %r14, %r14          # i = 0
.Lloop_cell:
        cmp     %r9, %r14
        jge     .Lend

        # loop over 7 variables
        xor     %r15, %r15          # var = 0
.Lloop_var:
        cmp     $7, %r15
        jge     .Lnext_cell

        # compute base offsets
        # s0 at q[(i)*7 + var]
        # s1 at q[(i+1)*7 + var]
        # s2 at q[(i+2)*7 + var]
        # s3 at q[(i+3)*7 + var]
        # s4 at q[(i+4)*7 + var]

        mov     %r14, %rax          # i
        imul    $7, %rax, %rax
        add     %r15, %rax          # offset for i
        mov     %rax, 48(%rsp)      # store base offset for s0

        add     $7, %rax            # s1 offset
        mov     %rax, 56(%rsp)

        add     $7, %rax            # s2 offset
        mov     %rax, 64(%rsp)

        add     $7, %rax            # s3 offset
        mov     %rax, 72(%rsp)

        add     $7, %rax            # s4 offset
        mov     %rax, 80(%rsp)

        # load s0 .. s4
        mov     48(%rsp), %rax
        movsd   (%r10,%rax,8), %xmm0   # s0
        mov     56(%rsp), %rax
        movsd   (%r10,%rax,8), %xmm1   # s1
        mov     64(%rsp), %rax
        movsd   (%r10,%rax,8), %xmm2   # s2
        mov     72(%rsp), %rax
        movsd   (%r10,%rax,8), %xmm3   # s3
        mov     80(%rsp), %rax
        movsd   (%r10,%rax,8), %xmm4   # s4

        # compute b1, b2, b3
        # b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
        movsd   %xmm0, %xmm5
        subsd   %xmm1, %xmm5
        subsd   %xmm1, %xmm5
        addsd   %xmm2, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .Lc_13_12(%rip), %xmm5

        movsd   %xmm0, %xmm6
        movsd   .Lc_4(%rip), %xmm7
        mulsd   %xmm1, %xmm7
        subsd   %xmm7, %xmm6
        movsd   .Lc_3(%rip), %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc_1_4(%rip), %xmm6
        addsd   %xmm6, %xmm5        # b1

        # b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
        movsd   %xmm1, %xmm6
        subsd   %xmm2, %xmm6
        subsd   %xmm2, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .Lc_13_12(%rip), %xmm6

        movsd   %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc_1_4(%rip), %xmm7
        addsd   %xmm7, %xmm6        # b2

        # b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
        movsd   %xmm2, %xmm7
        subsd   %xmm3, %xmm7
        subsd   %xmm3, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .Lc_13_12(%rip), %xmm7

        movsd   .Lc_3(%rip), %xmm8
        mulsd   %xmm2, %xmm8
        movsd   .Lc_4(%rip), %xmm9
        mulsd   %xmm3, %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .Lc_1_4(%rip), %xmm8
        addsd   %xmm8, %xmm7        # b3

        # store b1,b2,b3 to stack for later use
        movsd   %xmm5, 88(%rsp)
        movsd   %xmm6, 96(%rsp)
        movsd   %xmm7, 104(%rsp)

        # tau = |b1 - b3|
        movsd   %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .Labs_mask(%rip), %xmm8   # tau

        # compute c1 = 1 + tau/(b1 + 1e-36)
        movsd   .Lc_1e36(%rip), %xmm9
        addsd   %xmm9, %xmm5
        movsd   %xmm8, %xmm15
        divsd   %xmm5, %xmm15
        addsd   .Lc_1(%rip), %xmm15

        # c2 = 1 + tau/(b2 + 1e-36)
        movsd   .Lc_1e36(%rip), %xmm9
        addsd   %xmm9, %xmm6
        movsd   %xmm8, %xmm5
        divsd   %xmm6, %xmm5
        addsd   .Lc_1(%rip), %xmm5

        # c3 = 1 + tau/(b3 + 1e-36)
        movsd   .Lc_1e36(%rip), %xmm9
        addsd   %xmm9, %xmm7
        movsd   %xmm8, %xmm6
        divsd   %xmm7, %xmm6
        addsd   .Lc_1(%rip), %xmm6

        # store c1,c2,c3 on stack for convenience
        movsd   %xmm15, 32(%rsp)   # c1
        movsd   %xmm5, 40(%rsp)    # c2
        movsd   %xmm6, 24(%rsp)    # c3

        # right face candidates
        # R1 = (2*s0 - 7*s1 + 11*s2)/6
        movsd   .Lc_2(%rip), %xmm10
        mulsd   %xmm0, %xmm10
        movsd   .Lc_7(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        subsd   %xmm11, %xmm10
        movsd   .Lc_11(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .Lc_6(%rip), %xmm10

        # R2 = (-s1 + 5*s2 + 2*s3)/6
        movsd   .Lc_minus1(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .Lc_5(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        movsd   .Lc_2(%rip), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        divsd   .Lc_6(%rip), %xmm11

        # R3 = (2*s2 + 5*s3 - s4)/6
        movsd   .Lc_2(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        movsd   .Lc_5(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm4, %xmm12
        divsd   .Lc_6(%rip), %xmm12

        # load weights w1=0.1*c1, w2=0.6*c2, w3=0.3*c3
        movsd   32(%rsp), %xmm15   # c1
        mulsd   .Lc_0_1(%rip), %xmm15
        movsd   40(%rsp), %xmm5    # c2
        mulsd   .Lc_0_6(%rip), %xmm5
        movsd   24(%rsp), %xmm6    # c3
        mulsd   .Lc_0_3(%rip), %xmm6

        # sum weights
        movsd   %xmm15, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7

        # weighted sum of right candidates
        mulsd   %xmm10, %xmm15
        mulsd   %xmm11, %xmm5
        mulsd   %xmm12, %xmm6
        addsd   %xmm5, %xmm15
        addsd   %xmm6, %xmm15
        divsd   %xmm7, %xmm15      # right value

        # mix with s2: right = flat * right + (1-flat)*s2
        movsd   (%r11,%r14,8), %xmm14   # flat[i]
        movsd   .Lc_1(%rip), %xmm8
        subsd   %xmm14, %xmm8      # 1-flat
        mulsd   %xmm2, %xmm8
        mulsd   %xmm14, %xmm15
        addsd   %xmm8, %xmm15      # final right

        # store right value temporarily
        movsd   %xmm15, 0(%rsp)

        # left face candidates
        # L1 = (-s0 + 5*s1 + 2*s2)/6
        movsd   .Lc_minus1(%rip), %xmm10
        mulsd   %xmm0, %xmm10
        movsd   .Lc_5(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm11, %xmm10
        movsd   .Lc_2(%rip), %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .Lc_6(%rip), %xmm10

        # L2 = (2*s1 + 5*s2 - s3)/6
        movsd   .Lc_2(%rip), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   .Lc_5(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        subsd   %xmm3, %xmm11
        divsd   .Lc_6(%rip), %xmm11

        # L3 = (11*s2 - 7*s3 + 2*s4)/6
        movsd   .Lc_11(%rip), %xmm12
        mulsd   %xmm2, %xmm12
        movsd   .Lc_7(%rip), %xmm13
        mulsd   %xmm3, %xmm13
        subsd   %xmm13, %xmm12
        movsd   .Lc_2(%rip), %xmm13
        mulsd   %xmm4, %xmm13
        addsd   %xmm13, %xmm12
        divsd   .Lc_6(%rip), %xmm12

        # reload weights for left (same c's but different 0.3,0.6,0.1)
        movsd   32(%rsp), %xmm15   # c1
        mulsd   .Lc_0_3(%rip), %xmm15
        movsd   40(%rsp), %xmm5    # c2
        mulsd   .Lc_0_6(%rip), %xmm5
        movsd   24(%rsp), %xmm6    # c3
        mulsd   .Lc_0_1(%rip), %xmm6

        # sum
        movsd   %xmm15, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7

        # weighted sum
        mulsd   %xmm10, %xmm15
        mulsd   %xmm11, %xmm5
        mulsd   %xmm12, %xmm6
        addsd   %xmm5, %xmm15
        addsd   %xmm6, %xmm15
        divsd   %xmm7, %xmm15      # left value

        # mix with s2
        movsd   .Lc_1(%rip), %xmm8
        subsd   %xmm14, %xmm8      # 1-flat
        mulsd   %xmm2, %xmm8
        mulsd   %xmm14, %xmm15
        addsd   %xmm8, %xmm15      # final left

        # store left value in 8(%rsp)
        movsd   %xmm15, 8(%rsp)

        # if (right-s2)*(s2-left) <= 0 then both = s2
        movsd   0(%rsp), %xmm5     # right
        movsd   8(%rsp), %xmm6     # left
        movsd   %xmm5, %xmm7
        subsd   %xmm2, %xmm7       # right-s2
        movsd   %xmm2, %xmm8
        subsd   %xmm6, %xmm8       # s2-left
        mulsd   %xmm8, %xmm7
        xorpd   %xmm8, %xmm8
        ucomisd %xmm8, %xmm7
        ja      .Lskip_reset       # if >0 then skip

        # reset both to s2
        movsd   %xmm2, 0(%rsp)
        movsd   %xmm2, 8(%rsp)
.Lskip_reset:

        # clamp density and pressure for both faces
        # density is variable index 0, pressure is index 4
        # For output qm[7*i+var] and qp[7*i+var]
        mov     %r14, %rax
        imul    $7, %rax, %rax
        add     %r15, %rax          # offset for output

        # right face (qp) density (var 0) and pressure (var 4)
        movsd   0(%rsp), %xmm5      # right value
        # density clamp
        mov     %rax, %rcx
        movsd   120(%rsp), %xmm7    # smalldens
        ucomisd %xmm7, %xmm5
        jae     .Lskip_clamp_den_r
        movsd   %xmm7, %xmm5
.Lskip_clamp_den_r:
        mov     %r13, %rdx
        mov     %rcx, %r8
        movsd   %xmm5, (%rdx,%r8,8)

        # pressure clamp for right (var 4 = offset%7+4)
        # compute pressure offset = rax + (4 - var+7)%7? Actually var is 0..6, pressure is var == 4.
        # simpler: if r15 == 4 then need to clamp pressure; otherwise skip.
        cmpq    $4, %r15
        jne     .Lskip_pres_r
        movsd   0(%rsp), %xmm5
        movsd   112(%rsp), %xmm7    # smallpres
        ucomisd %xmm7, %xmm5
        jae     .Lskip_clamp_pres_r
        movsd   %xmm7, %xmm5
.Lskip_clamp_pres_r:
        mov     %r13, %rdx
        mov     %rcx, %r8
        movsd   %xmm5, (%rdx,%r8,8)

        # left face (qm)
        movsd   8(%rsp), %xmm6      # left value
        cmpq    $0, %r15
        jne     .Lskip_den_l
        movsd   120(%rsp), %xmm7
        ucomisd %xmm7, %xmm6
        jae     .Lskip_clamp_den_l
        movsd   %xmm7, %xmm6
.Lskip_clamp_den_l:
        mov     %r12, %rdx
        mov     %rcx, %r8
        movsd   %xmm6, (%rdx,%r8,8)

        cmpq    $4, %r15
        jne     .Lskip_pres_l
        movsd   8(%rsp), %xmm6
        movsd   112(%rsp), %xmm7
        ucomisd %xmm7, %xmm6
        jae     .Lskip_clamp_pres_l
        movsd   %xmm7, %xmm6
.Lskip_clamp_pres_l:
        mov     %r12, %rdx
        mov     %rcx, %r8
        movsd   %xmm6, (%rdx,%r8,8)

        # if not density/pressure, still need to store values to qm/qp
        # Actually store all variables:
        mov     %r13, %rdx
        mov     %rcx, %r8
        movsd   0(%rsp), %xmm5
        movsd   %xmm5, (%rdx,%r8,8)
        mov     %r12, %rdx
        mov     %rcx, %r8
        movsd   8(%rsp), %xmm6
        movsd   %xmm6, (%rdx,%r8,8)

        inc     %r15
        jmp     .Lloop_var

.Lnext_cell:
        inc     %r14
        jmp     .Lloop_cell

.Lend:
        add     $128, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .section .rodata
.Lc_13_12:  .double 1.0833333333333333
.Lc_1_4:    .double 0.25
.Lc_1:      .double 1.0
.Lc_0_1:    .double 0.1
.Lc_0_6:    .double 0.6
.Lc_0_3:    .double 0.3
.Lc_1e36:   .double 1e-36
.Lc_2:      .double 2.0
.Lc_3:      .double 3.0
.Lc_4:      .double 4.0
.Lc_5:      .double 5.0
.Lc_6:      .double 6.0
.Lc_7:      .double 7.0
.Lc_11:     .double 11.0
.Lc_minus1: .double -1.0
.Labs_mask: .quad 0x7fffffffffffffff

        .size   spark_weno, .-spark_weno

