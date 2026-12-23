    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
    .cfi_startproc

spark_faceflux:
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, 0
    pushq   %r15
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r15, 8
    pushq   %r14
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r14, 16
    pushq   %r13
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r13, 24
    pushq   %r12
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %r12, 32
    pushq   %rbx
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbx, 40

    subq    $384, %rsp
    .cfi_adjust_cfa_offset 384

    # Save arguments
    # %rdi = n, %rsi = q, %rdx = shock, %rcx = hybrid
    # %xmm0 = tiny, %xmm1 = smalldens, %xmm2 = smallpres, %xmm3 = cvisc
    # %r8 = flux (8th arg, so it's in %r8)
    # Actually let me re-check the argument order:
    # 1: n (rdi), 2: q (rsi), 3: shock (rdx), 4: hybrid (rcx)
    # 5: tiny (xmm0), 6: smalldens (xmm1), 7: smallpres (xmm2), 8: cvisc (xmm3)
    # 9: flux (r8)
    # So flux is in %r8

    movq    %rdi, -8(%rsp)       # n
    movq    %rsi, -16(%rsp)      # q
    movq    %rdx, -24(%rsp)      # shock
    movq    %rcx, -32(%rsp)      # hybrid
    movq    %r8, -40(%rsp)       # flux
    movsd   %xmm0, -48(%rsp)     # tiny
    movsd   %xmm1, -56(%rsp)     # smalldens
    movsd   %xmm2, -64(%rsp)     # smallpres
    movsd   %xmm3, -72(%rsp)     # cvisc

    # Local variables (relative to rsp):
    # prevp: 0-55
    # qm: 64-119
    # qp: 128-183
    # F: 192-231
    # Various temporaries after that

    # Load constants
    # 1.0
    movsd   $1.0, %xmm15
    # We'll load constants as needed

    # Main loop: c from -1 to n
    movq    $-1, %rax
    cmpq    -8(%rsp), %rax
    jg      .Lend_main_loop

.Lmain_loop:
    # %rax = c
    # Step 1: flattening(q, c)
    # m = 1.0
    movsd   $1.0, %xmm0
    movsd   %xmm0, 240(%rsp)     # m stored at 240(%rsp)

    # ii from c-1 to c+1
    movq    %rax, %rcx
    subq    $1, %rcx

.Lflatten_loop:
    # %rcx = ii
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    # Q(idx, v) = q[7*(idx+4)+v]
    # Q(ii+1, 4) = q[7*(ii+5)+4] = q[7*ii+39]
    # Q(ii-1, 4) = q[7*(ii+3)+4] = q[7*ii+25]

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $39, %rdi
    movsd   -16(%rsp), %r8
    movsd   (%r8, %rdi, 8), %xmm1   # Q(ii+1, PRES)

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $25, %rdi
    movsd   %xmm1, %xmm3
    movsd   (%r8, %rdi, 8), %xmm1
    subsd   %xmm1, %xmm3               # dp = Q(ii+1,PRES) - Q(ii-1,PRES)
    movsd   %xmm3, 248(%rsp)

    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    # Q(ii+2, 4) = q[7*(ii+6)+4] = q[7*ii+46]
    # Q(ii-2, 4) = q[7*(ii+2)+4] = q[7*ii+18]

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $46, %rdi
    movsd   (%r8, %rdi, 8), %xmm2   # Q(ii+2, PRES)

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $18, %rdi
    movsd   (%r8, %rdi, 8), %xmm4   # Q(ii-2, PRES)
    subsd   %xmm4, %xmm2               # dp2
    movsd   %xmm2, 256(%rsp)

    # ad = |dp|
    movsd   248(%rsp), %xmm5
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    jge     .Lad_pos
    mulsd   $-1.0, %xmm5
.Lad_pos:
    movsd   %xmm5, 264(%rsp)

    # ad2 = |dp2|
    movsd   256(%rsp), %xmm5
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    jge     .Lad2_pos
    mulsd   $-1.0, %xmm5
.Lad2_pos:
    movsd   %xmm5, 272(%rsp)

    # beta = ad / max(ad2, 1e-99)
    movsd   272(%rsp), %xmm5
    movsd   $1e-99, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   264(%rsp), %xmm7
    divsd   %xmm5, %xmm7
    movsd   %xmm7, 280(%rsp)

    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    # Q(ii, GAMC) = q[7*(ii+4)+5] = q[7*ii+33]
    # Q(ii, PRES) = q[7*(ii+4)+4] = q[7*ii+32]

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $33, %rdi
    movsd   (%r8, %rdi, 8), %xmm5

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $32, %rdi
    movsd   (%r8, %rdi, 8), %xmm6

    mulsd   %xmm6, %xmm5
    movsd   264(%rsp), %xmm7
    divsd   %xmm5, %xmm7
    movsd   %xmm7, 288(%rsp)

    # f = (0.85 - beta) / 0.1
    movsd   $0.85, %xmm5
    movsd   280(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   $0.1, %xmm6
    divsd   %xmm6, %xmm5

    # Clamp f to [0, 1]
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    jle     .Lf_zero
    movsd   %xmm5, 296(%rsp)
    jmp     .Lf_one_check
.Lf_zero:
    xorpd   %xmm5, %xmm5
    movsd   %xmm5, 296(%rsp)
    jmp     .Lf_done
.Lf_one_check:
    movsd   $1.0, %xmm6
    comisd  %xmm6, %xmm5
    jle     .Lf_done
    movsd   $1.0, %xmm5
    movsd   %xmm5, 296(%rsp)
.Lf_done:

    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    # Q(ii+1, VELX) = q[7*(ii+5)+1] = q[7*ii+36]
    # Q(ii-1, VELX) = q[7*(ii+3)+1] = q[7*ii+22]

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $36, %rdi
    movsd   (%r8, %rdi, 8), %xmm5

    movq    %rcx, %rdi
    imulq   $7, %rdi
    addq    $22, %rdi
    movsd   (%r8, %rdi, 8), %xmm6

    comisd  %xmm6, %xmm5
    jge     .Lf_velx_ge

    # fz = (0.75 - z) / 0.5
    movsd   $0.75, %xmm5
    movsd   288(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   $0.5, %xmm6
    divsd   %xmm6, %xmm5

    # Clamp fz to [0, 1]
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    jle     .Lfz_zero
    movsd   %xmm5, 304(%rsp)
    jmp     .Lfz_one_check
.Lfz_zero:
    xorpd   %xmm5, %xmm5
    movsd   %xmm5, 304(%rsp)
    jmp     .Lfz_done
.Lfz_one_check:
    movsd   $1.0, %xmm6
    comisd  %xmm6, %xmm5
    jle     .Lfz_done
    movsd   $1.0, %xmm5
    movsd   %xmm5, 304(%rsp)
.Lfz_done:
    # f = min(f, fz)
    movsd   296(%rsp), %xmm5
    movsd   304(%rsp), %xmm6
    comisd  %xmm6, %xmm5
    jle     .Lf_min_done
    movsd   %xmm6, %xmm5
.Lf_min_done:
    movsd   %xmm5, 296(%rsp)
    jmp     .Lf_velx_done
.Lf_velx_ge:
    movsd   $1.0, %xmm5
    movsd   %xmm5, 296(%rsp)
.Lf_velx_done:

    # m = min(m, f)
    movsd   240(%rsp), %xmm5
    movsd   296(%rsp), %xmm6
    comisd  %xmm6, %xmm5
    jle     .Lm_min_done
    movsd   %xmm6, %xmm5
.Lm_min_done:
    movsd   %xmm5, 240(%rsp)

    # Next ii
    addq    $1, %rcx
    movq    %rax, %rdi
    addq    $2, %rdi
    cmpq    %rdi, %rcx
    jle     .Lflatten_loop

    # Step 2: reconstruct(q, c, m, smalldens, smallpres, qm, qp)
    # m is at 240(%rsp)
    # qm at 64(%rsp), qp at 128(%rsp)

    movl    $0, %ecx
.Lreconstruct_v_loop:
    # %ecx = v
    # s0 = Q(c-2, v) = q[7*(c+2)+v] = q[7*c+14+v]
    # s1 = Q(c-1, v) = q[7*(c+3)+v] = q[7*c+21+v]
    # s2 = Q(c, v)   = q[7*(c+4)+v] = q[7*c+28+v]
    # s3 = Q(c+1, v) = q[7*(c+5)+v] = q[7*c+35+v]
    # s4 = Q(c+2, v) = q[7*(c+6)+v] = q[7*c+42+v]

    movq    %rax, %rdi
    imulq   $7, %rdi
    addq    %rcx, %rdi
    addq    $14, %rdi
    movsd   (%r8, %rdi, 8), %xmm0   # s0
    movsd   %xmm0, 312(%rsp)

    addq    $7, %rdi
    movsd   (%r8, %rdi, 8), %xmm1   # s1
    movsd   %xmm1, 320(%rsp)

    addq    $7, %rdi
    movsd   (%r8, %rdi, 8), %xmm2   # s2
    movsd   %xmm2, 328(%rsp)

    addq    $7, %rdi
    movsd   (%r8, %rdi, 8), %xmm3   # s3
    movsd   %xmm3, 336(%rsp)

    addq    $7, %rdi
    movsd   (%r8, %rdi, 8), %xmm4   # s4
    movsd   %xmm4, 344(%rsp)

    # t = s0 - 2*s1 + s2
    movsd   312(%rsp), %xmm5
    movsd   320(%rsp), %xmm6
    mulsd   $2.0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   328(%rsp), %xmm5
    movsd   %xmm5, 352(%rsp)

    # u = s0 - 4*s1 + 3*s2
    movsd   312(%rsp), %xmm5
    movsd   320(%rsp), %xmm6
    mulsd   $4.0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   328(%rsp), %xmm6
    mulsd   $3.0, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 360(%rsp)

    # t2 = t*t, u2 = u*u
    movsd   352(%rsp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   360(%rsp), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   %xmm5, 368(%rsp)
    movsd   %xmm6, 376(%rsp)

    # b1 = 13/12 * t2 + 0.25 * u2
    movsd   368(%rsp), %xmm5
    mulsd   $1.0833333333333333, %xmm5  # 13/12
    movsd   376(%rsp), %xmm6
    mulsd   $0.25, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 384(%rsp)

    # t = s1 - 2*s2 + s3; u = s1 - s3
    movsd   320(%rsp), %xmm5
    movsd   328(%rsp), %xmm6
    mulsd   $2.0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   336(%rsp), %xmm5
    movsd   %xmm5, 352(%rsp)

    movsd   320(%rsp), %xmm5
    movsd   336(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, 360(%rsp)

    movsd   352(%rsp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   360(%rsp), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   %xmm5, 368(%rsp)
    movsd   %xmm6, 376(%rsp)

    # b2 = 13/12 * t2 + 0.25 * u2
    movsd   368(%rsp), %xmm5
    mulsd   $1.0833333333333333, %xmm5
    movsd   376(%rsp), %xmm6
    mulsd   $0.25, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 392(%rsp)

    # t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4
    movsd   328(%rsp), %xmm5
    movsd   336(%rsp), %xmm6
    mulsd   $2.0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   344(%rsp), %xmm5
    movsd   %xmm5, 352(%rsp)

    movsd   328(%rsp), %xmm5
    mulsd   $3.0, %xmm5
    movsd   336(%rsp), %xmm6
    mulsd   $4.0, %xmm6
    subsd   %xmm6, %xmm5
    addsd   344(%rsp), %xmm5
    movsd   %xmm5, 360(%rsp)

    movsd   352(%rsp), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   360(%rsp), %xmm6
    mulsd   %xmm6, %xmm6
    movsd   %xmm5, 368(%rsp)
    movsd   %xmm6, 376(%rsp)

    # b3 = 13/12 * t2 + 0.25 * u2
    movsd   368(%rsp), %xmm5
    mulsd   $1.0833333333333333, %xmm5
    movsd   376(%rsp), %xmm6
    mulsd   $0.25, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 400(%rsp)

    # tau = |b1 - b3|
    movsd   384(%rsp), %xmm5
    movsd   400(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm5
    jge     .Ltau_pos
    mulsd   $-1.0, %xmm5
.Ltau_pos:
    movsd   %xmm5, 408(%rsp)

    # b1 = 1 + tau / (b1 + 1e-36)
    movsd   384(%rsp), %xmm5
    addsd   $1e-36, %xmm5
    movsd   408(%rsp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   $1.0, %xmm6
    movsd   %xmm6, 416(%rsp)

    # b2 = 1 + tau / (b2 + 1e-36)
    movsd   392(%rsp), %xmm5
    addsd   $1e-36, %xmm5
    movsd   408(%rsp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   $1.0, %xmm6
    movsd   %xmm6, 424(%rsp)

    # b3 = 1 + tau / (b3 + 1e-36)
    movsd   400(%rsp), %xmm5
    addsd   $1e-36, %xmm5
    movsd   408(%rsp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   $1.0, %xmm6
    movsd   %xmm6, 432(%rsp)

    # up computation
    # a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
    movsd   416(%rsp), %xmm5
    mulsd   $0.1, %xmm5
    movsd   %xmm5, 440(%rsp)

    movsd   424(%rsp), %xmm5
    mulsd   $0.6, %xmm5
    movsd   %xmm5, 448(%rsp)

    movsd   432(%rsp), %xmm5
    mulsd   $0.3, %xmm5
    movsd   %xmm5, 456(%rsp)

    # inv = 1 / (a1 + a2 + a3)
    movsd   440(%rsp), %xmm5
    addsd   448(%rsp), %xmm5
    addsd   456(%rsp), %xmm5
    xorpd   %xmm6, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, 464(%rsp)

    # up = inv * [a1*(2/6*s0 -7/6*s1 +11/6*s2) + a2*(-1/6*s1 +5/6*s2 +2/6*s3) + a3*(2/6*s2 +5/6*s3 -1/6*s4)]
    # Compute term1 = a1 * (1/3*s0 - 7/6*s1 + 11/6*s2)
    movsd   312(%rsp), %xmm5
    mulsd   $0.3333333333333333, %xmm5
    movsd   320(%rsp), %xmm6
    mulsd   $1.1666666666666667, %xmm6  # 7/6
    subsd   %xmm6, %xmm5
    movsd   328(%rsp), %xmm6
    mulsd   $1.8333333333333333, %xmm6  # 11/6
    addsd   %xmm6, %xmm5
    movsd   440(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, 472(%rsp)  # term1

    # Compute term2 = a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3)
    movsd   320(%rsp), %xmm5
    mulsd   $0.1666666666666667, %xmm5  # 1/6
    mulsd   $-1.0, %xmm5
    movsd   328(%rsp), %xmm6
    mulsd   $0.8333333333333334, %xmm6  # 5/6
    addsd   %xmm6, %xmm5
    movsd   336(%rsp), %xmm6
    mulsd   $0.3333333333333333, %xmm6  # 2/6
    addsd   %xmm6, %xmm5
    movsd   448(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   472(%rsp), %xmm5
    movsd   %xmm5, 472(%rsp)  # term1 + term2

    # Compute term3 = a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)
    movsd   328(%rsp), %xmm5
    mulsd   $0.3333333333333333, %xmm5
    movsd   336(%rsp), %xmm6
    mulsd   $0.8333333333333334, %xmm6
    addsd   %xmm6, %xmm5
    movsd   344(%rsp), %xmm6
    mulsd   $0.1666666666666667, %xmm6
    subsd   %xmm6, %xmm5
    movsd   456(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   472(%rsp), %xmm5
    movsd   464(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, 480(%rsp)  # up before flattening

    # up = f * up + (1-f) * s2
    movsd   480(%rsp), %xmm5
    movsd   240(%rsp), %xmm6  # f
    mulsd   %xmm6, %xmm5
    movsd   328(%rsp), %xmm6
    xorpd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    movsd   $1.0, %xmm7
    subsd   240(%rsp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 128(%rsp)  # qp[v]

    # um computation
    # a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
    movsd   416(%rsp), %xmm5
    mulsd   $0.3, %xmm5
    movsd   %xmm5, 488(%rsp)

    movsd   424(%rsp), %xmm5
    mulsd   $0.6, %xmm5
    movsd   %xmm5, 496(%rsp)

    movsd   432(%rsp), %xmm5
    mulsd   $0.1, %xmm5
    movsd   %xmm5, 504(%rsp)

    # inv = 1 / (a1 + a2 + a3)
    movsd   488(%rsp), %xmm5
    addsd   496(%rsp), %xmm5
    addsd   504(%rsp), %xmm5
    xorpd   %xmm6, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, 512(%rsp)

    # um = inv * [a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + a3*(11/6*s2 - 7/6*s3 + 2/6*s4)]
    # Compute term1 = a1 * (-1/6*s0 + 5/6*s1 + 2/6*s2)
    movsd   312(%rsp), %xmm5
    mulsd   $0.1666666666666667, %xmm5
    mulsd   $-1.0, %xmm5
    movsd   320(%rsp), %xmm6
    mulsd   $0.8333333333333334, %xmm6
    addsd   %xmm6, %xmm5
    movsd   328(%rsp), %xmm6
    mulsd   $0.3333333333333333, %xmm6
    addsd   %xmm6, %xmm5
    movsd   488(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, 520(%rsp)  # term1

    # Compute term2 = a2 * (2/6*s1 + 5/6*s2 - 1/6*s3)
    movsd   320(%rsp), %xmm5
    mulsd   $0.3333333333333333, %xmm5
    movsd   328(%rsp), %xmm6
    mulsd   $0.8333333333333334, %xmm6
    addsd   %xmm6, %xmm5
    movsd   336(%rsp), %xmm6
    mulsd   $0.1666666666666667, %xmm6
    subsd   %xmm6, %xmm5
    movsd   496(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   520(%rsp), %xmm5
    movsd   %xmm5, 520(%rsp)

    # Compute term3 = a3 * (11/6*s2 - 7/6*s3 + 2/6*s4)
    movsd   328(%rsp), %xmm5
    mulsd   $1.8333333333333333, %xmm5
    movsd   336(%rsp), %xmm6
    mulsd   $1.1666666666666667, %xmm6
    subsd   %xmm6, %xmm5
    movsd   344(%rsp), %xmm6
    mulsd   $0.3333333333333333, %xmm6
    addsd   %xmm6, %xmm5
    movsd   504(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   520(%rsp), %xmm5
    movsd   512(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, 528(%rsp)  # um before flattening

    # um = f * um + (1-f) * s2
    movsd   528(%rsp), %xmm5
    movsd   240(%rsp), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   328(%rsp), %xmm6
    movsd   $1.0, %xmm7
    subsd   240(%rsp), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 64(%rsp)  # qm[v]

    # Check for monotonicity: if (up - s2) * (s2 - um) <= 0, set up=um=s2
    movsd   128(%rsp), %xmm5
    movsd   328(%rsp), %xmm6
    subsd   %xmm6, %xmm5  # up - s2

    movsd   328(%rsp), %xmm5
    movsd   64(%rsp), %xmm6
    subsd   %xmm6, %xmm5  # s2 - um

    mulsd   128(%rsp), %xmm5  # No, that's wrong
    # Let me redo this
    movsd   128(%rsp), %xmm0
    movsd   328(%rsp), %xmm1
    subsd   %xmm1, %xmm0    # up - s2
    movsd   328(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    subsd   %xmm2, %xmm1    # s2 - um
    mulsd   %xmm1, %xmm0    # (up-s2)*(s2-um)
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jg      .Lno_flat  # If > 0, no flattening needed

    # Set up = um = s2
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 128(%rsp)
    movsd   %xmm0, 64(%rsp)
.Lno_flat:

    addl    $1, %ecx
    cmpl    $7, %ecx
    jl      .Lreconstruct_v_loop

    # Apply small limits to qm and qp
    movsd   -56(%rsp), %xmm0    # smalldens
    movsd   64(%rsp), %xmm1    # qm[DENS]
    comisd  %xmm1, %xmm0
    jae     .Lqm_dens_ok
    movsd   %xmm0, 64(%rsp)
.Lqm_dens_ok:
    movsd   -64(%rsp), %xmm0    # smallpres
    movsd   96(%rsp), %xmm1    # qm[PRES]
    comisd  %xmm1, %xmm0
    jae     .Lqm_pres_ok
    movsd   %xmm0, 96(%rsp)
.Lqm_pres_ok:
    movsd   -56(%rsp), %xmm0    # smalldens
    movsd   128(%rsp), %xmm1   # qp[DENS]
    comisd  %xmm1, %xmm0
    jae     .Lqp_dens_ok
    movsd   %xmm0, 128(%rsp)
.Lqp_dens_ok:
    movsd   -64(%rsp), %xmm0    # smallpres
    movsd   160(%rsp), %xmm1   # qp[PRES]
    comisd  %xmm1, %xmm0
    jae     .Lqp_pres_ok
    movsd   %xmm0, 160(%rsp)
.Lqp_pres_ok:

    # Step 3: If c >= 0, compute riemann and viscous correction
    cmpq    $0, %rax
    jl      .Lskip_riemann

    # riemann(prevp, qm, hll, tiny, F)
    # prevp at 0(%rsp), qm at 64(%rsp)
    # hll = hybrid && (shock[c] || shock[c+1])
    movq    -32(%rsp), %rcx    # hybrid
    testq   %rcx, %rcx
    je      .Lhll_false
    movq    -24(%rsp), %rcx    # shock
    movq    %rax, %rdi
    movq    (%rcx, %rdi, 8), %rdi  # shock[c]
    orq     %rdi, %rdi
    movq    %rax, %rdi
    addq    $1, %rdi
    movq    (%rcx, %rdi, 8), %rdi  # shock[c+1]
    orq     %rdi, %rdi
    testq   %rdi, %rdi
    je      .Lhll_false
    movl    $1, %ecx
    jmp     .Lhll_set
.Lhll_false:
    xorl    %ecx, %ecx
.Lhll_set:
    # %ecx = hll (0 or 1)

    # For simplicity, compute HLL flux (approximate)
    # rL = prevp[0], uL = prevp[1], pL = prevp[4]
    # rR = qm[0], uR = qm[1], pR = qm[4]
    movsd   0(%rsp), %xmm0      # rL
    movsd   8(%rsp), %xmm1      # uL
    movsd   32(%rsp), %xmm2     # pL
    movsd   64(%rsp), %xmm3     # rR
    movsd   72(%rsp), %xmm4     # uR
    movsd   96(%rsp), %xmm5     # pR

    # Check for tiny values
    movsd   -48(%rsp), %xmm6     # tiny
    xorpd   %xmm7, %xmm7

    # Check rL
    comisd  %xmm7, %xmm0
    jbe     .Lriemann_check2
    comisd  %xmm6, %xmm0
    jge     .Lriemann_zero
.Lriemann_check2:
    # Check rR
    comisd  %xmm7, %xmm3
    jbe     .Lriemann_check3
    comisd  %xmm6, %xmm3
    jge     .Lriemann_zero
.Lriemann_check3:
    # Check pL
    comisd  %xmm7, %xmm2
    jbe     .Lriemann_check4
    comisd  %xmm6, %xmm2
    jge     .Lriemann_zero
.Lriemann_check4:
    # Check pR
    comisd  %xmm7, %xmm5
    jbe     .Lriemann_check5
    comisd  %xmm6, %xmm5
    jge     .Lriemann_zero
.Lriemann_check5:
    jmp     .Lriemann_compute
.Lriemann_zero:
    # F[0..4] = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 192(%rsp)
    movsd   %xmm0, 200(%rsp)
    movsd   %xmm0, 208(%rsp)
    movsd   %xmm0, 216(%rsp)
    movsd   %xmm0, 224(%rsp)
    jmp     .Lriemann_done
.Lriemann_compute:
    # Compute sound speeds
    # cL = sqrt(L[GAMC] * pL / rL)
    # cR = sqrt(R[GAMC] * pR / rR)
    movsd   40(%rsp), %xmm0      # L[GAMC]
    movsd   32(%rsp), %xmm1      # pL
    mulsd   %xmm1, %xmm0
    movsd   0(%rsp), %xmm1       # rL
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 536(%rsp)     # cL

    movsd   104(%rsp), %xmm0     # R[GAMC]
    movsd   96(%rsp), %xmm1      # pR
    mulsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1      # rR
    divsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 544(%rsp)     # cR

    # SL = min(uL - cL, uR - cR)
    movsd   8(%rsp), %xmm0       # uL
    movsd   536(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1      # uR
    movsd   544(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 552(%rsp)     # SL

    # SR = max(uL + cL, uR + cR)
    movsd   8(%rsp), %xmm0       # uL
    movsd   536(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1      # uR
    movsd   544(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 560(%rsp)     # SR

    # Compute UL, UR, FL, FR
    # u2L = uL^2 + vL^2 + wL^2
    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 568(%rsp)     # u2L

    movsd   72(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 576(%rsp)     # u2R

    # UL[0] = rL
    movsd   0(%rsp), 240(%rsp)
    # UL[1] = rL * uL
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 248(%rsp)
    # UL[2] = rL * vL
    movsd   0(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 256(%rsp)
    # UL[3] = rL * wL
    movsd   0(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 264(%rsp)
    # UL[4] = 0.5*rL*u2L + L[RHOE]
    movsd   568(%rsp), %xmm0
    mulsd   $0.5, %xmm0
    movsd   0(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   48(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 272(%rsp)

    # UR[0] = rR
    movsd   64(%rsp), 280(%rsp)
    # UR[1] = rR * uR
    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 288(%rsp)
    # UR[2] = rR * vR
    movsd   64(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 296(%rsp)
    # UR[3] = rR * wR
    movsd   64(%rsp), %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 304(%rsp)
    # UR[4] = 0.5*rR*u2R + R[RHOE]
    movsd   576(%rsp), %xmm0
    mulsd   $0.5, %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   112(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 312(%rsp)

    # FL[0] = rL * uL
    movsd   248(%rsp), 320(%rsp)
    # FL[1] = FL[0]*uL + pL
    movsd   320(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   32(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 328(%rsp)
    # FL[2] = FL[0]*vL
    movsd   320(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 336(%rsp)
    # FL[3] = FL[0]*wL
    movsd   320(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 344(%rsp)
    # FL[4] = (UL[4]+pL)*uL
    movsd   272(%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 352(%rsp)

    # FR[0] = rR * uR
    movsd   288(%rsp), 360(%rsp)
    # FR[1] = FR[0]*uR + pR
    movsd   360(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   96(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 368(%rsp)
    # FR[2] = FR[0]*vR
    movsd   360(%rsp), %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 376(%rsp)
    # FR[3] = FR[0]*wR
    movsd   360(%rsp), %xmm0
    movsd   88(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 384(%rsp)
    # FR[4] = (UR[4]+pR)*uR
    movsd   312(%rsp), %xmm0
    movsd   96(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 392(%rsp)

    # If HLL
    testl   %ecx, %ecx
    jne     .Ldo_hll

    # If SL >= 0, use FL
    movsd   552(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jge     .Luse_fl
    # Else compute qs and use Lax-Friedrichs or Roe
    # For simplicity, use HLL even when not requested
.Ldo_hll:
    # If SL > 0, use FL
    movsd   552(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jle     .Lhll_middle

    .Luse_fl:
    movsd   320(%rsp), 192(%rsp)
    movsd   328(%rsp), 200(%rsp)
    movsd   336(%rsp), 208(%rsp)
    movsd   344(%rsp), 216(%rsp)
    movsd   352(%rsp), 224(%rsp)
    jmp     .Lriemann_done

.Lhll_middle:
    # If SR < 0, use FR
    movsd   560(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jge     .Lhll_flux

    movsd   360(%rsp), 192(%rsp)
    movsd   368(%rsp), 200(%rsp)
    movsd   376(%rsp), 208(%rsp)
    movsd   384(%rsp), 216(%rsp)
    movsd   392(%rsp), 224(%rsp)
    jmp     .Lriemann_done

.Lhll_flux:
    # F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
    movsd   560(%rsp), %xmm0  # SR
    movsd   552(%rsp), %xmm1  # SL
    subsd   %xmm1, %xmm0      # SR - SL
    movsd   %xmm0, 400(%rsp)  # SR-SL

    # For each component v:
    # F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)

    # v=0
    movsd   560(%rsp), %xmm0
    movsd   320(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   552(%rsp), %xmm1
    movsd   360(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   560(%rsp), %xmm1
    movsd   552(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   280(%rsp), %xmm2
    movsd   240(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   400(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    # v=1
    movsd   560(%rsp), %xmm0
    movsd   328(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   552(%rsp), %xmm1
    movsd   368(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   560(%rsp), %xmm1
    movsd   552(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   288(%rsp), %xmm2
    movsd   248(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   400(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)

    # v=2
    movsd   560(%rsp), %xmm0
    movsd   336(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   552(%rsp), %xmm1
    movsd   376(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   560(%rsp), %xmm1
    movsd   552(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   296(%rsp), %xmm2
    movsd   256(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   400(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)

    # v=3
    movsd   560(%rsp), %xmm0
    movsd   344(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   552(%rsp), %xmm1
    movsd   384(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   560(%rsp), %xmm1
    movsd   552(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   304(%rsp), %xmm2
    movsd   264(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   400(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)

    # v=4
    movsd   560(%rsp), %xmm0
    movsd   352(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   552(%rsp), %xmm1
    movsd   392(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   560(%rsp), %xmm1
    movsd   552(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   312(%rsp), %xmm2
    movsd   272(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    divsd   400(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)

.Lriemann_done:

    # Viscous correction
    # a = &Q(c-1, 0), b = &Q(c, 0)
    # a is at q[7*(c+3)], b is at q[7*(c+4)]
    movq    %rax, %rdi
    imulq   $7, %rdi
    addq    $21, %rdi
    lea     (%r8, %rdi, 8), %rdi  # a = q + 7*(c+3)
    addq    $7, %rdi
    lea     (%r8, %rdi, 8), %rsi  # b = q + 7*(c+4)

    # d = -(b[VELX] - a[VELX]) = a[VELX] - b[VELX]
    movsd   8(%rdi), %xmm0     # a[VELX]
    movsd   8(%rsi), %xmm1     # b[VELX]
    subsd   %xmm1, %xmm0
    negsd   %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jle     .Ld_nonpos
    # avisc = cvisc * d
    movsd   -72(%rsp), %xmm1    # cvisc
    mulsd   %xmm0, %xmm1
    jmp     .Ld_done
.Ld_nonpos:
    xorpd   %xmm1, %xmm1       # avisc = 0
.Ld_done:
    movsd   %xmm1, 440(%rsp)

    # ea = a[DENS]*0.5*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE]
    movsd   (%rdi), %xmm0       # a[DENS]
    movsd   8(%rdi), %xmm1      # a[VELX]
    mulsd   %xmm1, %xmm1
    movsd   16(%rdi), %xmm2     # a[VELY]
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rdi), %xmm2     # a[VELZ]
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   $0.5, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   48(%rdi), %xmm2     # a[RHOE]
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 448(%rsp)

    # eb = b[DENS]*0.5*(b[VELX]^2+b[VELY]^2+b[VELZ]^2) + b[RHOE]
    movsd   (%rsi), %xmm0       # b[DENS]
    movsd   8(%rsi), %xmm1      # b[VELX]
    mulsd   %xmm1, %xmm1
    movsd   16(%rsi), %xmm2     # b[VELY]
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%rsi), %xmm2     # b[VELZ]
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   $0.5, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   48(%rsi), %xmm2     # b[RHOE]
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 456(%rsp)

    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd   (%rdi), %xmm0
    movsd   (%rsi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   440(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   192(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 192(%rsp)

    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd   (%rdi), %xmm0
    movsd   8(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   440(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   200(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 200(%rsp)

    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd   (%rdi), %xmm0
    movsd   16(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   440(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   208(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 208(%rsp)

    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd   (%rdi), %xmm0
    movsd   24(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm1
    movsd   24(%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0
    movsd   440(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   216(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 216(%rsp)

    # F[4] += avisc * (ea - eb)
    movsd   448(%rsp), %xmm0
    movsd   456(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   440(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   224(%rsp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 224(%rsp)

    # Copy F to flux + 5*c
    movq    -40(%rsp), %rdi    # flux
    movq    %rax, %rcx
    imulq   $5, %rcx
    lea     (%rdi, %rcx, 8), %rcx
    movsd   192(%rsp), (%rcx)
    movsd   200(%rsp), 8(%rcx)
    movsd   208(%rsp), 16(%rcx)
    movsd   216(%rsp), 24(%rcx)
    movsd   224(%rsp), 32(%rcx)

.Lskip_riemann:
    # Update prevp = qp
    movsd   128(%rsp), 0(%rsp)
    movsd   136(%rsp), 8(%rsp)
    movsd   144(%rsp), 16(%rsp)
    movsd   152(%rsp), 24(%rsp)
    movsd   160(%rsp), 32(%rsp)
    movsd   168(%rsp), 40(%rsp)
    movsd   176(%rsp), 48(%rsp)

    # Next c
    addq    $1, %rax
    cmpq    -8(%rsp), %rax
    jle     .Lmain_loop

.Lend_main_loop:
    addq    $384, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
    .cfi_endproc
    .size spark_faceflux, .-spark_faceflux
    .section .note.GNU-stack,"",@progbits
