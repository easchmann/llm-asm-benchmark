    .text
    .globl spark_weno
    .type spark_weno, @function

# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# SysV x86-64:
#   %rdi = n
#   %rsi = q
#   %rdx = flat
#   %rcx = smalldens
#   %r8  = smallpres
#   %r9  = qm
#   [rsp+8] = qp

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    64(%rsp), %r10       # qp
    movq    %rdi, %r11           # n
    movq    %rsi, %rbx           # q
    movq    %rdx, %r12           # flat
    movq    %r9,  %r13           # qm
    # %rcx = smalldens, %r8 = smallpres

    # Loop: for i = 0 to n-1
    xorl    %r14d, %r14d         # i = 0

L_loop_i:
    cmpq    %r11, %r14
    jge     L_done

    # Load f = flat[i]
    leaq    (%r12, %r14, 8), %r15
    movsd   (%r15), %xmm0        # f

    # v loop: v = 0..6
    xorl    %ecx, %ecx           # v = 0

L_loop_v:
    # Compute base address for s0: q + (i*7 + v)*8
    # s0 is variable v of cell i-2, which is q[(i+2-2)*7 + v] = q[i*7 + v]
    # Offset from q: (i*7 + v) * 8
    movq    %r14, %rax
    imulq   $7, %rax             # rax = i*7
    addq    %rcx, %rax           # rax = i*7 + v
    imulq   $8, %rax             # rax = (i*7 + v) * 8
    leaq    (%rbx, %rax), %r15   # r15 = q + (i*7+v)*8

    # Load s0..s4
    # s0 = cell i-2: q[i*7 + v]
    # s1 = cell i-1: q[(i+1)*7 + v] = q[i*7 + v + 56]
    # s2 = cell i:   q[(i+2)*7 + v] = q[i*7 + v + 112]
    # s3 = cell i+1: q[(i+3)*7 + v] = q[i*7 + v + 168]
    # s4 = cell i+2: q[(i+4)*7 + v] = q[i*7 + v + 224]
    movsd   (%r15),      %xmm1   # s0
    movsd   56(%r15),    %xmm2   # s1
    movsd   112(%r15),   %xmm3   # s2
    movsd   168(%r15),   %xmm4   # s3
    movsd   224(%r15),   %xmm5   # s4

    # Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    # t1 = s0 - 2*s1 + s2
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6         # 2*s1
    movsd   %xmm1, %xmm7
    subsd   %xmm6, %xmm7         # s0 - 2*s1
    addsd   %xmm3, %xmm7         # t1

    # t2 = s0 - 4*s1 + 3*s2
    movsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm8         # 2*s1
    addsd   %xmm8, %xmm8         # 4*s1
    movsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm9         # 2*s2
    addsd   %xmm3, %xmm9         # 3*s2
    movsd   %xmm1, %xmm10
    subsd   %xmm8, %xmm10        # s0 - 4*s1
    addsd   %xmm9, %xmm10        # t2

    # Square them
    mulsd   %xmm7, %xmm7         # t1^2
    mulsd   %xmm10, %xmm10       # t2^2

    # b1 = 13/12*t1^2 + 1/4*t2^2
    movsd   L13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    movsd   L1_4(%rip), %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm11       # b1
    movsd   %xmm11, 16(%rsp)     # store b1

    # Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    # u1 = s1 - 2*s2 + s3
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6         # 2*s2
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7         # s1 - 2*s2
    addsd   %xmm4, %xmm7         # u1

    # u2 = s1 - s3
    movsd   %xmm2, %xmm8
    subsd   %xmm4, %xmm8         # u2

    # Square
    mulsd   %xmm7, %xmm7         # u1^2
    mulsd   %xmm8, %xmm8         # u2^2

    # b2 = 13/12*u1^2 + 1/4*u2^2
    movsd   L13_12(%rip), %xmm9
    mulsd   %xmm7, %xmm9
    movsd   L1_4(%rip), %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm9        # b2
    movsd   %xmm9, 24(%rsp)      # store b2

    # Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    # v1 = s2 - 2*s3 + s4
    movsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm6         # 2*s3
    movsd   %xmm3, %xmm7
    subsd   %xmm6, %xmm7         # s2 - 2*s3
    addsd   %xmm5, %xmm7         # v1

    # v2 = 3*s2 - 4*s3 + s4
    movsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm8         # 2*s2
    addsd   %xmm3, %xmm8         # 3*s2
    movsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm9         # 2*s3
    addsd   %xmm9, %xmm9         # 4*s3
    movsd   %xmm8, %xmm10
    subsd   %xmm9, %xmm10        # 3*s2 - 4*s3
    addsd   %xmm5, %xmm10        # v2

    # Square
    mulsd   %xmm7, %xmm7         # v1^2
    mulsd   %xmm10, %xmm10       # v2^2

    # b3 = 13/12*v1^2 + 1/4*v2^2
    movsd   L13_12(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    movsd   L1_4(%rip), %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm11       # b3
    movsd   %xmm11, 32(%rsp)     # store b3

    # tau = |b1 - b3|
    movsd   16(%rsp), %xmm11     # b1
    movsd   32(%rsp), %xmm12     # b3
    subsd   %xmm12, %xmm11       # b1 - b3
    ucomisd %xmm11, %xmm11
    jge     L_tau_nonneg
    # Negate
    xorpd   %xmm11, %xmm11
    movsd   Lneg1(%rip), %xmm12
    mulsd   %xmm12, %xmm11
L_tau_nonneg:
    movsd   %xmm11, 40(%rsp)     # store tau

    # c1 = 1 + tau/(b1 + 1e-36)
    movsd   16(%rsp), %xmm11     # b1
    movsd   L1e_36(%rip), %xmm12
    addsd   %xmm12, %xmm11       # b1 + eps
    movsd   40(%rsp), %xmm13     # tau
    divsd   %xmm11, %xmm13
    movsd   L1(%rip), %xmm14
    addsd   %xmm14, %xmm13       # c1
    movsd   %xmm13, 48(%rsp)     # store c1

    # c2 = 1 + tau/(b2 + 1e-36)
    movsd   24(%rsp), %xmm11     # b2
    movsd   L1e_36(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   40(%rsp), %xmm13
    divsd   %xmm11, %xmm13
    movsd   L1(%rip), %xmm14
    addsd   %xmm14, %xmm13       # c2
    movsd   %xmm13, 56(%rsp)     # store c2

    # c3 = 1 + tau/(b3 + 1e-36)
    movsd   32(%rsp), %xmm11     # b3
    movsd   L1e_36(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   40(%rsp), %xmm13
    divsd   %xmm11, %xmm13
    movsd   L1(%rip), %xmm14
    addsd   %xmm14, %xmm13       # c3
    movsd   %xmm13, 64(%rsp)     # store c3

    # Right face: d1=0.1, d2=0.6, d3=0.3
    # a1 = 0.1*c1, a2 = 0.6*c2, a3 = 0.3*c3
    movsd   48(%rsp), %xmm11     # c1
    movsd   L01(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # a1
    movsd   %xmm11, 72(%rsp)     # store a1

    movsd   56(%rsp), %xmm11     # c2
    movsd   L06(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # a2
    movsd   %xmm11, 80(%rsp)     # store a2

    movsd   64(%rsp), %xmm11     # c3
    movsd   L03(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # a3
    movsd   %xmm11, 88(%rsp)     # store a3

    # sum = a1 + a2 + a3
    movsd   72(%rsp), %xmm11
    addsd   80(%rsp), %xmm11
    addsd   88(%rsp), %xmm11     # sum
    movsd   %xmm11, 96(%rsp)     # store sum

    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd   72(%rsp), %xmm11
    movsd   96(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 104(%rsp)    # w1

    movsd   80(%rsp), %xmm11
    movsd   96(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 112(%rsp)    # w2

    movsd   88(%rsp), %xmm11
    movsd   96(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 120(%rsp)    # w3

    # term1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   %xmm1, %xmm11        # s0
    addsd   %xmm11, %xmm11       # 2*s0
    movsd   %xmm2, %xmm12        # s1
    movsd   L7(%rip), %xmm13
    mulsd   %xmm13, %xmm12       # 7*s1
    subsd   %xmm12, %xmm11       # 2*s0 - 7*s1
    movsd   %xmm3, %xmm14        # s2
    movsd   L11(%rip), %xmm15
    mulsd   %xmm15, %xmm14       # 11*s2
    addsd   %xmm14, %xmm11       # 2*s0 - 7*s1 + 11*s2
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 128(%rsp)    # term1

    # term2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   %xmm2, %xmm11        # s1
    movsd   Lneg1(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # -s1
    movsd   %xmm3, %xmm13        # s2
    movsd   L5(%rip), %xmm14
    mulsd   %xmm14, %xmm13       # 5*s2
    addsd   %xmm13, %xmm11       # -s1 + 5*s2
    movsd   %xmm4, %xmm15        # s3
    addsd   %xmm15, %xmm15       # 2*s3
    addsd   %xmm15, %xmm11       # -s1 + 5*s2 + 2*s3
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 136(%rsp)    # term2

    # term3 = (2*s2 + 5*s3 - s4)/6
    movsd   %xmm3, %xmm11        # s2
    addsd   %xmm11, %xmm11       # 2*s2
    movsd   %xmm4, %xmm12        # s3
    movsd   L5(%rip), %xmm13
    mulsd   %xmm13, %xmm12       # 5*s3
    addsd   %xmm12, %xmm11       # 2*s2 + 5*s3
    movsd   %xmm5, %xmm14        # s4
    movsd   Lneg1(%rip), %xmm15
    mulsd   %xmm15, %xmm14       # -s4
    addsd   %xmm14, %xmm11       # 2*s2 + 5*s3 - s4
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 144(%rsp)    # term3

    # r = w1*term1 + w2*term2 + w3*term3
    movsd   104(%rsp), %xmm11    # w1
    movsd   128(%rsp), %xmm12    # term1
    mulsd   %xmm12, %xmm11
    movsd   112(%rsp), %xmm13    # w2
    movsd   136(%rsp), %xmm14    # term2
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm11
    movsd   120(%rsp), %xmm15    # w3
    movsd   144(%rsp), %xmm12    # term3
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm11
    movsd   %xmm11, 152(%rsp)    # store r

    # Left face: d1=0.3, d2=0.6, d3=0.1
    movsd   48(%rsp), %xmm11     # c1
    movsd   L03(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # a1_left
    movsd   %xmm11, 160(%rsp)    # store a1_left

    movsd   56(%rsp), %xmm11     # c2
    movsd   L06(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # a2_left
    movsd   %xmm11, 168(%rsp)    # store a2_left

    movsd   64(%rsp), %xmm11     # c3
    movsd   L01(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # a3_left
    movsd   %xmm11, 176(%rsp)    # store a3_left

    # sum_left
    movsd   160(%rsp), %xmm11
    addsd   168(%rsp), %xmm11
    addsd   176(%rsp), %xmm11
    movsd   %xmm11, 184(%rsp)    # store sum_left

    # w1_l = a1_l/sum_l, etc.
    movsd   160(%rsp), %xmm11
    movsd   184(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 192(%rsp)    # w1_l

    movsd   168(%rsp), %xmm11
    movsd   184(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 200(%rsp)    # w2_l

    movsd   176(%rsp), %xmm11
    movsd   184(%rsp), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 208(%rsp)    # w3_l

    # term1_l = (-s0 + 5*s1 + 2*s2)/6
    movsd   %xmm1, %xmm11        # s0
    movsd   Lneg1(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # -s0
    movsd   %xmm2, %xmm13        # s1
    movsd   L5(%rip), %xmm14
    mulsd   %xmm14, %xmm13       # 5*s1
    addsd   %xmm13, %xmm11       # -s0 + 5*s1
    movsd   %xmm3, %xmm15        # s2
    addsd   %xmm15, %xmm15       # 2*s2
    addsd   %xmm15, %xmm11       # -s0 + 5*s1 + 2*s2
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 216(%rsp)    # term1_l

    # term2_l = (2*s1 + 5*s2 - s3)/6
    movsd   %xmm2, %xmm11        # s1
    addsd   %xmm11, %xmm11       # 2*s1
    movsd   %xmm3, %xmm12        # s2
    movsd   L5(%rip), %xmm13
    mulsd   %xmm13, %xmm12       # 5*s2
    addsd   %xmm12, %xmm11       # 2*s1 + 5*s2
    movsd   %xmm4, %xmm14        # s3
    movsd   Lneg1(%rip), %xmm15
    mulsd   %xmm15, %xmm14       # -s3
    addsd   %xmm14, %xmm11       # 2*s1 + 5*s2 - s3
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 224(%rsp)    # term2_l

    # term3_l = (11*s2 - 7*s3 + 2*s4)/6
    movsd   %xmm3, %xmm11        # s2
    movsd   L11(%rip), %xmm12
    mulsd   %xmm12, %xmm11       # 11*s2
    movsd   %xmm4, %xmm13        # s3
    movsd   L7(%rip), %xmm14
    mulsd   %xmm14, %xmm13       # 7*s3
    subsd   %xmm13, %xmm11       # 11*s2 - 7*s3
    movsd   %xmm5, %xmm15        # s4
    addsd   %xmm15, %xmm15       # 2*s4
    addsd   %xmm15, %xmm11       # 11*s2 - 7*s3 + 2*s4
    movsd   L6(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   %xmm11, 232(%rsp)    # term3_l

    # l = w1_l*term1_l + w2_l*term2_l + w3_l*term3_l
    movsd   192(%rsp), %xmm11    # w1_l
    movsd   216(%rsp), %xmm12    # term1_l
    mulsd   %xmm12, %xmm11
    movsd   200(%rsp), %xmm13    # w2_l
    movsd   224(%rsp), %xmm14    # term2_l
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm11
    movsd   208(%rsp), %xmm15    # w3_l
    movsd   232(%rsp), %xmm12    # term3_l
    mulsd   %xmm12, %xmm15
    addsd   %xmm15, %xmm11
    movsd   %xmm11, 240(%rsp)    # store l

    # Blend: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd   %xmm0, %xmm11        # f
    movsd   152(%rsp), %xmm12    # r
    mulsd   %xmm12, %xmm11       # f*r
    movsd   L1(%rip), %xmm13
    subsd   %xmm0, %xmm13        # 1-f
    movsd   %xmm3, %xmm14        # s2
    mulsd   %xmm14, %xmm13       # (1-f)*s2
    addsd   %xmm13, %xmm11       # r_blended
    movsd   %xmm11, 152(%rsp)    # update r

    movsd   %xmm0, %xmm11        # f
    movsd   240(%rsp), %xmm12    # l
    mulsd   %xmm12, %xmm11       # f*l
    movsd   L1(%rip), %xmm13
    subsd   %xmm0, %xmm13        # 1-f
    movsd   %xmm3, %xmm14        # s2
    mulsd   %xmm14, %xmm13       # (1-f)*s2
    addsd   %xmm13, %xmm11       # l_blended
    movsd   %xmm11, 240(%rsp)    # update l

    # Check: if (r-s2)*(s2-l) <= 0, then r=s2, l=s2
    movsd   152(%rsp), %xmm11    # r
    movsd   %xmm3, %xmm12        # s2
    subsd   %xmm12, %xmm11       # r - s2
    movsd   %xmm3, %xmm13        # s2
    movsd   240(%rsp), %xmm14    # l
    subsd   %xmm14, %xmm13       # s2 - l
    mulsd   %xmm13, %xmm11       # (r-s2)*(s2-l)
    ucomisd %xmm11, %xmm11
    jg      L_no_clamp
    # Clamp
    movsd   %xmm3, %xmm11        # s2
    movsd   %xmm11, 152(%rsp)    # r = s2
    movsd   %xmm11, 240(%rsp)    # l = s2
L_no_clamp:

    # Store to qp and qm: qp[7*i+v] = r, qm[7*i+v] = l
    # Offset = (i*7 + v) * 8
    movq    %r14, %rax
    imulq   $7, %rax
    addq    %rcx, %rax
    imulq   $8, %rax

    movsd   152(%rsp), %xmm11    # r
    movsd   %xmm11, (%r10, %rax) # qp
    movsd   240(%rsp), %xmm11    # l
    movsd   %xmm11, (%r13, %rax) # qm

    # Next v
    addl    $1, %ecx
    cmpl    $6, %ecx
    jle     L_loop_v

    # After v loop: clamp density and pressure for cell i
    # qm[7*i+0] = max(qm[7*i+0], smalldens)
    # qm[7*i+4] = max(qm[7*i+4], smallpres)
    # qp[7*i+0] = max(qp[7*i+0], smalldens)
    # qp[7*i+4] = max(qp[7*i+4], smallpres)
    movq    %r14, %rax
    imulq   $56, %rax            # i*56

    # qm density (offset 0)
    movsd   (%r13, %rax), %xmm11
    movsd   %rcx, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, (%r13, %rax)

    # qm pressure (offset 32)
    movsd   32(%r13, %rax), %xmm11
    movsd   %r8, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, 32(%r13, %rax)

    # qp density
    movsd   (%r10, %rax), %xmm11
    movsd   %rcx, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, (%r10, %rax)

    # qp pressure
    movsd   32(%r10, %rax), %xmm11
    movsd   %r8, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   %xmm11, 32(%r10, %rax)

    # Next i
    addq    $1, %r14
    jmp     L_loop_i

L_done:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
L13_12:
    .double 1.0833333333333333
L1_4:
    .double 0.25
L1e_36:
    .double 1e-36
L01:
    .double 0.1
L06:
    .double 0.6
L03:
    .double 0.3
L6:
    .double 6.0
L7:
    .double 7.0
L11:
    .double 11.0
L5:
    .double 5.0
L1:
    .double 1.0
Lneg1:
    .double -1.0
    .previous
