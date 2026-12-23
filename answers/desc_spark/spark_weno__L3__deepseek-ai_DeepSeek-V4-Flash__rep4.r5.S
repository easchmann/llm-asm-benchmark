        .text
        .globl  spark_weno
        .type   spark_weno, @function

# spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)
# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp

        .p2align 4
spark_weno:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $128, %rsp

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

        xor     %r15, %r15          # var = 0
.Lloop_var:
        cmp     $7, %r15
        jge     .Lnext_cell

        # Compute base offsets for s0..s4
        mov     %r14, %rax
        imul    $7, %rax, %rax
        add     %r15, %rax          # offset for s0
        mov     %rax, 48(%rsp)
        add     $7, %rax
        mov     %rax, 56(%rsp)      # s1
        add     $7, %rax
        mov     %rax, 64(%rsp)      # s2
        add     $7, %rax
        mov     %rax, 72(%rsp)      # s3
        add     $7, %rax
        mov     %rax, 80(%rsp)      # s4

        # Load s0..s4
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

        # Compute b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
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

        # Compute b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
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

        # Compute b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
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

        movsd   %xmm5, 88(%rsp)     # b1
        movsd   %xmm6, 96(%rsp)     # b2
        movsd   %xmm7, 104(%rsp)    # b3

        # tau = |b1 - b3|
        movsd   %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .Labs_mask(%rip), %xmm8

        # c1 = 1 + tau/(b1 + 1e-36)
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

        movsd   %xmm15, 32(%rsp)   # c1
        movsd   %xmm5, 40(%rsp)    # c2
        movsd   %xmm6, 24(%rsp)    # c3

        # Right face candidates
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

        # Weights for right: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3
        movsd   32(%rsp), %xmm15
        mulsd   .Lc_0_1(%rip), %xmm15
        movsd   40(%rsp), %xmm5
        mulsd   .Lc_0_6(%rip), %xmm5
        movsd   24(%rsp), %xmm6
        mulsd   .Lc_0_3(%rip), %xmm6

        movsd   %xmm15, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7

        mulsd   %xmm10, %xmm15
        mulsd   %xmm11, %xmm5
        mulsd   %xmm12, %xmm6
        addsd   %xmm5, %xmm15
        addsd   %xmm6, %xmm15
        divsd   %xmm7, %xmm15      # right value

        movsd   (%r11,%r14,8), %xmm14   # flat[i]
        movsd   .Lc_1(%rip), %xmm8
        subsd   %xmm14, %xmm8
        mulsd   %xmm2, %xmm8
        mulsd   %xmm14, %xmm15
        addsd   %xmm8, %xmm15      # final right

        movsd   %xmm15, 0(%rsp)

        # Left face candidates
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

        # Weights for left: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3
        movsd   32(%rsp), %xmm15
        mulsd   .Lc_0_3(%rip), %xmm15
        movsd   40(%rsp), %xmm5
        mulsd   .Lc_0_6(%rip), %xmm5
        movsd   24(%rsp), %xmm6
        mulsd   .Lc_0_1(%rip), %xmm6

        movsd   %xmm15, %xmm7
        addsd   %xmm5, %xmm7
        addsd   %xmm6, %xmm7

        mulsd   %xmm10, %xmm15
        mulsd   %xmm11, %xmm5
        mulsd   %xmm12, %xmm6
        addsd   %xmm5, %xmm15
        addsd   %xmm6, %xmm15
        divsd   %xmm7, %xmm15      # left value

        movsd   .Lc_1(%rip), %xmm8
        subsd   %xmm14, %xmm8
        mulsd   %xmm2, %xmm8
        mulsd   %xmm14, %xmm15
        addsd   %xmm8, %xmm15      # final left

        movsd   %xmm15, 8(%rsp)

        # Check monotonicity condition
        movsd   0(%rsp), %xmm5     # right
        movsd   8(%rsp), %xmm6     # left
        movsd   %xmm5, %xmm7
        subsd   %xmm2, %xmm7       # right-s2
        movsd   %xmm2, %xmm8
        subsd   %xmm6, %xmm8       # s2-left
        mulsd   %xmm8, %xmm7
        xorpd   %xmm8, %xmm8
        ucomisd %xmm8, %xmm7
        ja      .Lskip_reset

        movsd   %xmm2, 0(%rsp)
        movsd   %xmm2, 8(%rsp)
.Lskip_reset:

        # Store right face value to qp
        mov     %r14, %rax
        imul    $7, %rax, %rax
        add     %r15, %rax
        movsd   0(%rsp), %xmm5
        mov     %r13, %rdx
        mov     %rax, %rcx
        movsd   %xmm5, (%rdx,%rcx,8)

        # Store left face value to qm
        movsd   8(%rsp), %xmm6
        mov     %r12, %rdx
        mov     %rax, %rcx
        movsd   %xmm6, (%rdx,%rcx,8)

        # Apply density clamping (var 0) for both faces
        cmpq    $0, %r15
        jne     .Lskip_den_clamp
        movsd   120(%rsp), %xmm7    # smalldens
        # right face
        movsd   0(%rsp), %xmm5
        ucomisd %xmm7, %xmm5
        jae     .Lskip_r_den
        movsd   %xmm7, %xmm5
.Lskip_r_den:
        mov     %r13, %rdx
        mov     %rax, %rcx
        movsd   %xmm5, (%rdx,%rcx,8)
        # left face
        movsd   8(%rsp), %xmm6
        ucomisd %xmm7, %xmm6
        jae     .Lskip_l_den
        movsd   %xmm7, %xmm6
.Lskip_l_den:
        mov     %r12, %rdx
        mov     %rax, %rcx
        movsd   %xmm6, (%rdx,%rcx,8)
        jmp     .Lskip_den_done
.Lskip_den_clamp:
.Lskip_den_done:

        # Apply pressure clamping (var 4) for both faces
        cmpq    $4, %r15
        jne     .Lskip_pres_clamp
        movsd   112(%rsp), %xmm7    # smallpres
        # right face
        movsd   0(%rsp), %xmm5
        ucomisd %xmm7, %xmm5
        jae     .Lskip_r_pres
        movsd   %xmm7, %xmm5
.Lskip_r_pres:
        mov     %r13, %rdx
        mov     %rax, %rcx
        movsd   %xmm5, (%rdx,%rcx,8)
        # left face
        movsd   8(%rsp), %xmm6
        ucomisd %xmm7, %xmm6
        jae     .Lskip_l_pres
        movsd   %xmm7, %xmm6
.Lskip_l_pres:
        mov     %r12, %rdx
        mov     %rax, %rcx
        movsd   %xmm6, (%rdx,%rcx,8)
        jmp     .Lskip_pres_done
.Lskip_pres_clamp:
.Lskip_pres_done:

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
