# spark_weno.S — x86-64, AT&T syntax, System V ABI.
# Uses SSE2/AVX/AVX2 — no AVX-512.
# Synopsis:
#   void spark_weno(long n, const double *q, const double *flat, 
#                   double smalldens, double smallpres, double *qm, double *qp)
# Argument registers (SysV): rdi=n, rsi=q, rdx=flat, xmm0=smalldens, 
#                            xmm1=smallpres, rcx=qm, r8=qp

    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save scalar args that come in XMM
    movsd   %xmm0, -40(%rbp)    # smalldens
    movsd   %xmm1, -48(%rbp)    # smallpres

    # rdi=n, rsi=q, rdx=flat, rcx=qm, r8=qp already in place

    # Main loop over i from 0 to n-1
    xorl    %r15d, %r15d        # i = 0

.Louter:
    cmpq    %rdi, %r15
    jge     .Ldone

    # Load flat[i] -> xmm7
    movsd   (%rdx,%r15,8), %xmm7

    # Loop over v from 0..6
    xorl    %r14d, %r14d        # v = 0

.Lvloop:
    cmpl    $7, %r14d
    jge     .Lfv

    # Compute base pointer for q[i-2] = q[7*i+14+v]
    movq    %r15, %rax
    imulq   $7, %rax
    addq    $14, %rax
    addq    %rsi, %rax
    leaq    (%rax,%r14,8), %rax

    # Load s0..s4
    movsd   -16(%rax), %xmm0    # s0
    movsd   -8(%rax), %xmm1     # s1
    movsd   (%rax), %xmm2       # s2
    movsd   8(%rax), %xmm3      # s3
    movsd   16(%rax), %xmm4     # s4

    # Save s2 for later blending
    movapd  %xmm2, %xmm14       # s2 in xmm14

    # --- Compute b1,b2,b3, tau ---
    # b1: t = s0 - 2s1 + s2 ; u = s0 - 4s1 + 3s2
    movapd  %xmm0, %xmm5        # t = s0
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5        # s0-2s1
    addsd   %xmm2, %xmm5        # +s2 => t

    movapd  %xmm0, %xmm6        # u = s0
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6
    subsd   %xmm1, %xmm6        # s0-3s1
    subsd   %xmm1, %xmm6        # s0-4s1
    movapd  %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8        # 3*s2
    addsd   %xmm8, %xmm6        # u = s0-4s1+3s2

    mulsd   %xmm5, %xmm5        # t^2
    mulsd   %xmm6, %xmm6        # u^2
    movsd   .Lc13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm5        # 13/12*t^2
    movsd   .Lc0_25(%rip), %xmm9
    mulsd   %xmm9, %xmm6        # 1/4*u^2
    addsd   %xmm6, %xmm5        # b1 in xmm5

    # b2: t = s1 - 2s2 + s3; u = s1 - s3
    movapd  %xmm1, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6        # s1-2s2
    addsd   %xmm3, %xmm6        # +s3 => t

    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8        # u = s1-s3

    mulsd   %xmm6, %xmm6
    mulsd   %xmm8, %xmm8
    movsd   .Lc13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm6
    movsd   .Lc0_25(%rip), %xmm9
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm6        # b2 in xmm6

    # b3: t = s2 - 2s3 + s4; u = 3s2 - 4s3 + s4
    movapd  %xmm2, %xmm8
    subsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8        # t = s2-2s3+s4

    movapd  %xmm2, %xmm10       # 3*s2
    addsd   %xmm10, %xmm10
    addsd   %xmm2, %xmm10

    movapd  %xmm3, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm11      # 4*s3
    subsd   %xmm11, %xmm10      # 3s2-4s3
    addsd   %xmm4, %xmm10       # +s4 => u

    mulsd   %xmm8, %xmm8
    mulsd   %xmm10, %xmm10
    movsd   .Lc13_12(%rip), %xmm9
    mulsd   %xmm9, %xmm8
    movsd   .Lc0_25(%rip), %xmm9
    mulsd   %xmm9, %xmm10
    addsd   %xmm10, %xmm8       # b3 in xmm8

    # tau = |b1 - b3|
    movapd  %xmm5, %xmm10
    subsd   %xmm8, %xmm10
    andpd   .Labs_mask(%rip), %xmm10   # absolute value

    # Update b1 = 1 + tau/(b1+1e-36)
    movapd  %xmm5, %xmm11
    addsd   .Lc_1e36(%rip), %xmm11
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lc_1(%rip), %xmm12
    movapd  %xmm12, %xmm5

    # b2' = 1 + tau/(b2+1e-36)
    movapd  %xmm6, %xmm11
    addsd   .Lc_1e36(%rip), %xmm11
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lc_1(%rip), %xmm12
    movapd  %xmm12, %xmm6

    # b3' = 1 + tau/(b3+1e-36)
    movapd  %xmm8, %xmm11
    addsd   .Lc_1e36(%rip), %xmm11
    movapd  %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lc_1(%rip), %xmm12
    movapd  %xmm12, %xmm8

    # --- Compute up ---
    # a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd   .Lc0_1(%rip), %xmm9
    mulsd   %xmm5, %xmm9        # a1
    movapd  %xmm9, %xmm12       # save a1
    movsd   .Lc0_6(%rip), %xmm9
    mulsd   %xmm6, %xmm9        # a2
    movapd  %xmm9, %xmm13       # save a2
    movsd   .Lc0_3(%rip), %xmm9
    mulsd   %xmm8, %xmm9        # a3
    movapd  %xmm9, %xmm11       # save a3

    # inv = 1/(a1+a2+a3)
    movapd  %xmm12, %xmm10
    addsd   %xmm13, %xmm10
    addsd   %xmm11, %xmm10
    movsd   .Lc_1(%rip), %xmm15
    divsd   %xmm10, %xmm15      # inv

    # term1 = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2)
    movsd   .Lc2_6(%rip), %xmm10
    mulsd   %xmm0, %xmm10
    movsd   .Lcn7_6(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm10
    movsd   .Lc11_6(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm10
    mulsd   %xmm12, %xmm10
    mulsd   %xmm15, %xmm10

    # term2 = inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
    movsd   .Lcn1_6(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   .Lc5_6(%rip), %xmm11
    mulsd   %xmm2, %xmm11
    addsd   %xmm11, %xmm9
    movsd   .Lc2_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm9
    mulsd   %xmm13, %xmm9
    mulsd   %xmm15, %xmm9
    addsd   %xmm9, %xmm10

    # term3 = inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4)
    movsd   .Lc2_6(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   .Lc5_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm9
    movsd   .Lcn1_6(%rip), %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm9
    mulsd   %xmm11, %xmm9       # multiply by a3 — fix: use saved a3
    movapd  %xmm11, %xmm14      # write a3 later

    # Actually we need to recover: a3 was stored in xmm11 but overwritten.  
    # We'll recompute a3.
    movsd   .Lc0_3(%rip), %xmm9
    mulsd   %xmm8, %xmm9        # a3
    movapd  %xmm9, %xmm14       # save a3
    # redo term3 properly
    movsd   .Lc2_6(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   .Lc5_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm9
    movsd   .Lcn1_6(%rip), %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm9
    mulsd   %xmm14, %xmm9
    mulsd   %xmm15, %xmm9
    addsd   %xmm9, %xmm10       # up in xmm10

    # Blend up: up = f*up + (1-f)*s2
    movapd  %xmm7, %xmm9
    mulsd   %xmm10, %xmm9       # f*up
    movapd  .Lc_1(%rip), %xmm10
    subsd   %xmm7, %xmm10       # 1-f
    mulsd   %xmm14_s2, %xmm10   # need s2 saved — we have xmm14 as s2 originally, but we clobbered it
    # We'll use xmm14 as s2? It was used for a3. Let's reload s2 from stack or recompute.
    # Actually we saved s2 in xmm14 earlier, but used it for a3. Let's just reload s2 from memory.
    movsd   (%rax), %xmm11     # s2 again
    mulsd   %xmm11, %xmm10     # (1-f)*s2
    addsd   %xmm9, %xmm10       # up final in xmm10

    # --- Compute um ---
    # a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd   .Lc0_3(%rip), %xmm9
    mulsd   %xmm5, %xmm9        # a1
    movapd  %xmm9, %xmm12       # save a1
    movsd   .Lc0_6(%rip), %xmm9
    mulsd   %xmm6, %xmm9        # a2
    movapd  %xmm9, %xmm13       # save a2
    movsd   .Lc0_1(%rip), %xmm9
    mulsd   %xmm8, %xmm9        # a3
    movapd  %xmm9, %xmm14       # save a3

    # inv = 1/(a1+a2+a3)
    movapd  %xmm12, %xmm11
    addsd   %xmm13, %xmm11
    addsd   %xmm14, %xmm11
    movsd   .Lc_1(%rip), %xmm15
    divsd   %xmm11, %xmm15      # inv

    # term1 = inv*a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
    movsd   .Lcn1_6(%rip), %xmm9
    mulsd   %xmm0, %xmm9
    movsd   .Lc5_6(%rip), %xmm10
    mulsd   %xmm1, %xmm10
    addsd   %xmm10, %xmm9
    movsd   .Lc2_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm12, %xmm9
    mulsd   %xmm15, %xmm9

    # term2 = inv*a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
    movsd   .Lc2_6(%rip), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   .Lc5_6(%rip), %xmm11
    mulsd   %xmm2, %xmm11
    addsd   %xmm11, %xmm10
    movsd   .Lcn1_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm13, %xmm10
    mulsd   %xmm15, %xmm10
    addsd   %xmm10, %xmm9

    # term3 = inv*a3*(11/6*s2 - 7/6*s3 + 2/6*s4)
    movsd   .Lc11_6(%rip), %xmm10
    mulsd   %xmm2, %xmm10
    movsd   .Lcn7_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm10
    movsd   .Lc2_6(%rip), %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm14, %xmm10
    mulsd   %xmm15, %xmm10
    addsd   %xmm10, %xmm9       # um in xmm9

    # Blend um: um = f*um + (1-f)*s2
    movapd  %xmm7, %xmm10
    mulsd   %xmm9, %xmm10       # f*um
    movsd   (%rax), %xmm11     # s2
    movapd  .Lc_1(%rip), %xmm9
    subsd   %xmm7, %xmm9        # 1-f
    mulsd   %xmm11, %xmm9       # (1-f)*s2
    addsd   %xmm9, %xmm10       # um final in xmm10

    # Check condition: (up-s2)*(s2-um) <= 0
    movsd   (%rax), %xmm11     # s2
    movapd  %xmm11, %xmm12     # s2
    subsd   %xmm10, %xmm12     # s2-um
    movapd  %xmm11, %xmm13     # s2
    movapd  %xmm10, %xmm9      # up
    subsd   %xmm11, %xmm9      # up-s2
    mulsd   %xmm12, %xmm9      # (up-s2)*(s2-um)
    xorps   %xmm12, %xmm12     # zero
    ucomisd %xmm12, %xmm9
    ja      .Lstore
    # Set up=um=s2
    movapd  %xmm11, %xmm10     # up = s2
    # um = s2 also

.Lstore:
    # Store qp[7*i+v] = up, qm[7*i+v] = um
    movq    %r15, %rax
    imulq   $7, %rax
    addq    %r14, %rax
    movsd   %xmm10, (%r8,%rax,8)   # qp
    movsd   %xmm11, (%rcx,%rax,8)   # qm

    incq    %r14
    jmp     .Lvloop

.Lfv:
    # After v loop, apply clamps for this i
    movq    %r15, %rax
    imulq   $7, %rax

    # qp density
    movsd   (%r8,%rax,8), %xmm0
    movsd   -40(%rbp), %xmm1    # smalldens
    ucomisd %xmm1, %xmm0
    jb      .Lclamp_qp_dens
    jmp     .Lcheck_qp_pres
.Lclamp_qp_dens:
    movsd   %xmm1, (%r8,%rax,8)
.Lcheck_qp_pres:
    movsd   32(%r8,%rax,8), %xmm0
    movsd   -48(%rbp), %xmm1    # smallpres
    ucomisd %xmm1, %xmm0
    jb      .Lclamp_qp_pres
    jmp     .Lcheck_qm_dens
.Lclamp_qp_pres:
    movsd   %xmm1, 32(%r8,%rax,8)
.Lcheck_qm_dens:
    movsd   (%rcx,%rax,8), %xmm0
    movsd   -40(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lclamp_qm_dens
    jmp     .Lcheck_qm_pres
.Lclamp_qm_dens:
    movsd   %xmm1, (%rcx,%rax,8)
.Lcheck_qm_pres:
    movsd   32(%rcx,%rax,8), %xmm0
    movsd   -48(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lclamp_qm_pres
    jmp     .Lnext_i
.Lclamp_qm_pres:
    movsd   %xmm1, 32(%rcx,%rax,8)

.Lnext_i:
    incq    %r15
    jmp     .Louter

.Ldone:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lc13_12:  .double 1.0833333333333333
.Lc0_25:   .double 0.25
.Lc0_1:    .double 0.1
.Lc0_6:    .double 0.6
.Lc0_3:    .double 0.3
.Lc2_6:    .double 0.3333333333333333
.Lc5_6:    .double 0.8333333333333334
.Lc11_6:   .double 1.8333333333333333
.Lcn1_6:   .double -0.16666666666666666
.Lcn7_6:   .double -1.1666666666666667
.Lc_1:     .double 1.0
.Lc_1e36:  .double 1e-36
.Labs_mask: .quad 0x7fffffffffffffff

    .size spark_weno, .-spark_weno
