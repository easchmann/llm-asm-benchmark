        .section .rodata
        .p2align 3
.LC_half:
        .double 0.5

        .text
        .p2align 4
        .globl spark_riemann
        .type spark_riemann, @function

spark_riemann:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $384, %rsp

        # r12 = left state, initially qp of cell -1
        # r13 = right state, initially qm of cell 0
        # r14 = current five-component flux
        # r15 = &shock[f]
        # rbx = number of faces remaining
        # r10 = hybrid
        movq    %rdx, %r12
        leaq    56(%rsi), %r13
        movq    %r9, %r14
        movq    %rcx, %r15
        leaq    1(%rdi), %rbx
        movq    %r8, %r10
        movsd   %xmm0, 0(%rsp)          # tiny
        pxor    %xmm15, %xmm15          # permanent double zero

        # Local stack layout:
        #   0 tiny, 8 S_L, 16 S_R, 24 N_L, 32 N_R
        #  40 q*, 48 p*, 56 D_L, 64 D_R
        #  80 E_L, 88 E_R
        #  96..128 F_L, 136..168 F_R
        # 176..208 U_L, 216..248 U_R
        # 256..288 U*_L, 296..328 U*_R

.Lface_loop:
        # Vacuum/low-density-low-pressure test.  The positivity tests are
        # retained even though the specified inputs have positive rho and p.
        movsd   0(%r12), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     .Lcheck_left_p
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero_flux

.Lcheck_left_p:
        movsd   32(%r12), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     .Lcheck_right_rho
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero_flux

.Lcheck_right_rho:
        movsd   0(%r13), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     .Lcheck_right_p
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero_flux

.Lcheck_right_p:
        movsd   32(%r13), %xmm0
        ucomisd %xmm15, %xmm0
        jbe     .Lstates_ok
        ucomisd 0(%rsp), %xmm0
        jb      .Lzero_flux

.Lstates_ok:
        # Sound speeds: xmm0 = c_L, xmm1 = c_R.
        movsd   40(%r12), %xmm0
        mulsd   32(%r12), %xmm0
        divsd   0(%r12), %xmm0
        sqrtsd  %xmm0, %xmm0

        movsd   40(%r13), %xmm1
        mulsd   32(%r13), %xmm1
        divsd   0(%r13), %xmm1
        sqrtsd  %xmm1, %xmm1

        # S_L = min(u_L-c_L, u_R-c_R).
        movsd   8(%r12), %xmm2
        subsd   %xmm0, %xmm2
        movsd   8(%r13), %xmm3
        subsd   %xmm1, %xmm3
        minsd   %xmm3, %xmm2
        movsd   %xmm2, 8(%rsp)

        # S_R = max(u_L+c_L, u_R+c_R).
        movsd   8(%r12), %xmm2
        addsd   %xmm0, %xmm2
        movsd   8(%r13), %xmm3
        addsd   %xmm1, %xmm3
        maxsd   %xmm3, %xmm2
        movsd   %xmm2, 16(%rsp)

        # Construct U_L and F_L, and save E_L.
        movsd   8(%r12), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r12), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r12), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0(%r12), %xmm0
        mulsd   .LC_half(%rip), %xmm0
        addsd   48(%r12), %xmm0
        movsd   %xmm0, 80(%rsp)         # E_L
        movsd   %xmm0, 208(%rsp)        # U_L[4]

        movsd   0(%r12), %xmm1          # rho
        movsd   %xmm1, 176(%rsp)        # U_L[0]
        movsd   8(%r12), %xmm2          # u
        movsd   %xmm1, %xmm3
        mulsd   %xmm2, %xmm3            # rho*u
        movsd   %xmm3, 184(%rsp)        # U_L[1]
        movsd   %xmm3, 96(%rsp)         # F_L[0]

        movsd   %xmm3, %xmm4
        mulsd   %xmm2, %xmm4
        addsd   32(%r12), %xmm4
        movsd   %xmm4, 104(%rsp)        # F_L[1]

        movsd   16(%r12), %xmm2         # v
        movsd   %xmm1, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 192(%rsp)        # U_L[2]
        movsd   %xmm3, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 112(%rsp)        # F_L[2]

        movsd   24(%r12), %xmm2         # w
        movsd   %xmm1, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 200(%rsp)        # U_L[3]
        movsd   %xmm3, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 120(%rsp)        # F_L[3]

        addsd   32(%r12), %xmm0         # E_L+p_L
        mulsd   8(%r12), %xmm0
        movsd   %xmm0, 128(%rsp)        # F_L[4]

        # Construct U_R and F_R, and save E_R.
        movsd   8(%r13), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r13), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r13), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0(%r13), %xmm0
        mulsd   .LC_half(%rip), %xmm0
        addsd   48(%r13), %xmm0
        movsd   %xmm0, 88(%rsp)         # E_R
        movsd   %xmm0, 248(%rsp)        # U_R[4]

        movsd   0(%r13), %xmm1
        movsd   %xmm1, 216(%rsp)        # U_R[0]
        movsd   8(%r13), %xmm2
        movsd   %xmm1, %xmm3
        mulsd   %xmm2, %xmm3
        movsd   %xmm3, 224(%rsp)        # U_R[1]
        movsd   %xmm3, 136(%rsp)        # F_R[0]

        movsd   %xmm3, %xmm4
        mulsd   %xmm2, %xmm4
        addsd   32(%r13), %xmm4
        movsd   %xmm4, 144(%rsp)        # F_R[1]

        movsd   16(%r13), %xmm2
        movsd   %xmm1, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 232(%rsp)        # U_R[2]
        movsd   %xmm3, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 152(%rsp)        # F_R[2]

        movsd   24(%r13), %xmm2
        movsd   %xmm1, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   %xmm4, 240(%rsp)        # U_R[3]
        movsd   %xmm3, %xmm5
        mulsd   %xmm2, %xmm5
        movsd   %xmm5, 160(%rsp)        # F_R[3]

        addsd   32(%r13), %xmm0
        mulsd   8(%r13), %xmm0
        movsd   %xmm0, 168(%rsp)        # F_R[4]

        # Choose HLLE only in hybrid mode next to a flagged cell.
        testq   %r10, %r10
        je      .Lhllc
        movq    0(%r15), %rax
        orq     8(%r15), %rax
        testq   %rax, %rax
        je      .Lhllc

        # HLLE.
        movsd   8(%rsp), %xmm0          # S_L
        ucomisd %xmm15, %xmm0
        ja      .Lout_FL                # S_L > 0

        movsd   16(%rsp), %xmm1         # S_R
        ucomisd %xmm15, %xmm1
        jb      .Lout_FR                # S_R < 0

        # xmm0=S_L, xmm1=S_R, xmm2=S_R-S_L, xmm3=S_R*S_L.
        movsd   %xmm1, %xmm2
        subsd   %xmm0, %xmm2
        movsd   %xmm1, %xmm3
        mulsd   %xmm0, %xmm3
        xorl    %eax, %eax

.Lhlle_components:
        movsd   96(%rsp,%rax), %xmm4     # F_L[v]
        mulsd   %xmm1, %xmm4             # S_R*F_L[v]
        movsd   136(%rsp,%rax), %xmm5
        mulsd   %xmm0, %xmm5             # S_L*F_R[v]
        subsd   %xmm5, %xmm4

        movsd   216(%rsp,%rax), %xmm5
        subsd   176(%rsp,%rax), %xmm5    # U_R[v]-U_L[v]
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm2, %xmm4
        movsd   %xmm4, 0(%r14,%rax)

        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lhlle_components
        jmp     .Lnext_face

.Lhllc:
        movsd   8(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jae     .Lout_FL                # S_L >= 0

        # N_R = S_R-u_R and N_L = S_L-u_L.
        movsd   16(%rsp), %xmm0
        subsd   8(%r13), %xmm0
        movsd   %xmm0, 32(%rsp)

        movsd   8(%rsp), %xmm1
        subsd   8(%r12), %xmm1
        movsd   %xmm1, 24(%rsp)

        # q* numerator.
        movsd   224(%rsp), %xmm2        # rho_R*u_R
        mulsd   %xmm0, %xmm2
        movsd   184(%rsp), %xmm3        # rho_L*u_L
        mulsd   %xmm1, %xmm3
        subsd   %xmm3, %xmm2
        addsd   32(%r12), %xmm2
        subsd   32(%r13), %xmm2

        # q* denominator, followed by the division.
        movsd   0(%r13), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   0(%r12), %xmm4
        mulsd   %xmm1, %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm3, %xmm2
        movsd   %xmm2, 40(%rsp)         # q*

        # p* = rho_L*N_L*(q*-u_L)+p_L.
        movsd   0(%r12), %xmm0
        mulsd   24(%rsp), %xmm0
        movsd   40(%rsp), %xmm1
        subsd   8(%r12), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%r12), %xmm0
        movsd   %xmm0, 48(%rsp)

        movsd   40(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jae     .Lleft_star             # q* >= 0

        movsd   16(%rsp), %xmm0
        ucomisd %xmm15, %xmm0
        jae     .Lright_star            # q* < 0 and S_R >= 0
        jmp     .Lout_FR

.Lleft_star:
        # D_L = S_L-q*.
        movsd   8(%rsp), %xmm0
        subsd   40(%rsp), %xmm0
        movsd   %xmm0, 56(%rsp)

        # U*_L[0] = rho_L*N_L/D_L.
        movsd   0(%r12), %xmm1
        mulsd   24(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 256(%rsp)

        movsd   %xmm1, %xmm2
        mulsd   40(%rsp), %xmm2
        movsd   %xmm2, 264(%rsp)        # U*_L[1]

        # U*_L[2] = rho_L*v_L*N_L/D_L.
        movsd   0(%r12), %xmm2
        mulsd   16(%r12), %xmm2
        mulsd   24(%rsp), %xmm2
        divsd   56(%rsp), %xmm2
        movsd   %xmm2, 272(%rsp)

        # U*_L[3] = rho_L*w_L*N_L/D_L.
        movsd   0(%r12), %xmm2
        mulsd   24(%r12), %xmm2
        mulsd   24(%rsp), %xmm2
        divsd   56(%rsp), %xmm2
        movsd   %xmm2, 280(%rsp)

        # U*_L[4] = (E_L*N_L+p*q*-p_L*u_L)/D_L.
        movsd   80(%rsp), %xmm2
        mulsd   24(%rsp), %xmm2
        movsd   48(%rsp), %xmm3
        mulsd   40(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   32(%r12), %xmm3
        mulsd   8(%r12), %xmm3
        subsd   %xmm3, %xmm2
        divsd   56(%rsp), %xmm2
        movsd   %xmm2, 288(%rsp)

        # F = F_L + S_L*(U*_L-U_L).
        movsd   8(%rsp), %xmm0
        xorl    %eax, %eax
.Lleft_star_components:
        movsd   256(%rsp,%rax), %xmm1
        subsd   176(%rsp,%rax), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   96(%rsp,%rax), %xmm1
        movsd   %xmm1, 0(%r14,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lleft_star_components
        jmp     .Lnext_face

.Lright_star:
        # D_R = S_R-q*.
        movsd   16(%rsp), %xmm0
        subsd   40(%rsp), %xmm0
        movsd   %xmm0, 64(%rsp)

        # U*_R[0] = rho_R*N_R/D_R.
        movsd   0(%r13), %xmm1
        mulsd   32(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 296(%rsp)

        movsd   %xmm1, %xmm2
        mulsd   40(%rsp), %xmm2
        movsd   %xmm2, 304(%rsp)        # U*_R[1]

        movsd   0(%r13), %xmm2
        mulsd   16(%r13), %xmm2
        mulsd   32(%rsp), %xmm2
        divsd   64(%rsp), %xmm2
        movsd   %xmm2, 312(%rsp)        # U*_R[2]

        movsd   0(%r13), %xmm2
        mulsd   24(%r13), %xmm2
        mulsd   32(%rsp), %xmm2
        divsd   64(%rsp), %xmm2
        movsd   %xmm2, 320(%rsp)        # U*_R[3]

        # U*_R[4] = (E_R*N_R+p*q*-p_R*u_R)/D_R.
        movsd   88(%rsp), %xmm2
        mulsd   32(%rsp), %xmm2
        movsd   48(%rsp), %xmm3
        mulsd   40(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   32(%r13), %xmm3
        mulsd   8(%r13), %xmm3
        subsd   %xmm3, %xmm2
        divsd   64(%rsp), %xmm2
        movsd   %xmm2, 328(%rsp)

        # F = F_R + S_R*(U*_R-U_R).
        movsd   16(%rsp), %xmm0
        xorl    %eax, %eax
.Lright_star_components:
        movsd   296(%rsp,%rax), %xmm1
        subsd   216(%rsp,%rax), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   136(%rsp,%rax), %xmm1
        movsd   %xmm1, 0(%r14,%rax)
        addq    $8, %rax
        cmpq    $40, %rax
        jne     .Lright_star_components
        jmp     .Lnext_face

.Lout_FL:
        movq    96(%rsp), %rax
        movq    %rax, 0(%r14)
        movq    104(%rsp), %rax
        movq    %rax, 8(%r14)
        movq    112(%rsp), %rax
        movq    %rax, 16(%r14)
        movq    120(%rsp), %rax
        movq    %rax, 24(%r14)
        movq    128(%rsp), %rax
        movq    %rax, 32(%r14)
        jmp     .Lnext_face

.Lout_FR:
        movq    136(%rsp), %rax
        movq    %rax, 0(%r14)
        movq    144(%rsp), %rax
        movq    %rax, 8(%r14)
        movq    152(%rsp), %rax
        movq    %rax, 16(%r14)
        movq    160(%rsp), %rax
        movq    %rax, 24(%r14)
        movq    168(%rsp), %rax
        movq    %rax, 32(%r14)
        jmp     .Lnext_face

.Lzero_flux:
        xorl    %eax, %eax
        movq    %rax, 0(%r14)
        movq    %rax, 8(%r14)
        movq    %rax, 16(%r14)
        movq    %rax, 24(%r14)
        movq    %rax, 32(%r14)

.Lnext_face:
        addq    $56, %r12
        addq    $56, %r13
        addq    $40, %r14
        addq    $8, %r15
        decq    %rbx
        jne     .Lface_loop

        addq    $384, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
