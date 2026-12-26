.text
.globl spark_weno

# void spark_weno(long n, const double *q, const double *flat, 
#                 double smalldens, double smallpres, double *qm, double *qp)
# Arguments:
#   rdi = n
#   rsi = q
#   rdx = flat
#   xmm0 = smalldens
#   xmm1 = smallpres
#   rcx = qm
#   r8  = qp

.align 16
spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $176, %rsp          # local storage

    # Save smalldens and smallpres
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)

    xor %r9, %r9            # i = 0
.Lloop_i:
    cmp %rdi, %r9
    jge .Ldone

    # Load flat[i] into xmm13
    movsd (%rdx,%r9,8), %xmm13
    movsd %xmm13, -24(%rbp)  # save f

    # For each variable 0..6
    xor %r10, %r10          # v = 0
.Lloop_v:
    cmp $7, %r10
    jge .Lloop_i_end

    # Compute base offset = 7*i + v
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax          # rax = 7*i + v

    # Load s0..s4 from q[rax + k*7] for k=0..4
    movsd (%rsi,%rax,8), %xmm0       # s0
    movsd 56(%rsi,%rax,8), %xmm1     # s1
    movsd 112(%rsi,%rax,8), %xmm2    # s2
    movsd 168(%rsi,%rax,8), %xmm3    # s3
    movsd 224(%rsi,%rax,8), %xmm4    # s4

    # Store s0..s4 to stack for reuse
    movsd %xmm0, -72(%rbp)
    movsd %xmm1, -64(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -48(%rbp)
    movsd %xmm4, -40(%rbp)

    # --- Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---
    movsd -72(%rbp), %xmm5   # s0
    movsd -64(%rbp), %xmm6   # s1
    movsd -56(%rbp), %xmm7   # s2

    # t1 = s0 - 2*s1 + s2
    movsd %xmm6, %xmm8
    addsd %xmm6, %xmm8        # 2*s1
    subsd %xmm8, %xmm5        # s0 - 2*s1
    addsd %xmm7, %xmm5        # + s2
    mulsd %xmm5, %xmm5        # t1^2
    mulsd .Lconst_13_12(%rip), %xmm5

    # t2 = s0 - 4*s1 + 3*s2
    movsd -72(%rbp), %xmm8
    movsd %xmm6, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm9, %xmm9        # 4*s1
    subsd %xmm9, %xmm8        # s0 - 4*s1
    movsd %xmm7, %xmm9
    addsd %xmm9, %xmm9
    addsd %xmm7, %xmm9        # 3*s2
    addsd %xmm9, %xmm8        # t2
    mulsd %xmm8, %xmm8
    mulsd .Lconst_quarter(%rip), %xmm8
    addsd %xmm8, %xmm5        # b1 in xmm5

    # --- Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---
    movsd -64(%rbp), %xmm8   # s1
    movsd -56(%rbp), %xmm9   # s2
    movsd -48(%rbp), %xmm10  # s3

    # t1 = s1 - 2*s2 + s3
    movsd %xmm8, %xmm11
    movsd %xmm9, %xmm12
    addsd %xmm12, %xmm12      # 2*s2
    subsd %xmm12, %xmm11
    addsd %xmm10, %xmm11      # t1
    mulsd %xmm11, %xmm11
    mulsd .Lconst_13_12(%rip), %xmm11

    # t2 = s1 - s3
    movsd %xmm8, %xmm12
    subsd %xmm10, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .Lconst_quarter(%rip), %xmm12
    addsd %xmm12, %xmm11      # b2 in xmm11

    # --- Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---
    movsd -56(%rbp), %xmm8   # s2
    movsd -48(%rbp), %xmm9   # s3
    movsd -40(%rbp), %xmm10  # s4

    # t1 = s2 - 2*s3 + s4
    movsd %xmm8, %xmm12
    movsd %xmm9, %xmm14
    addsd %xmm14, %xmm14      # 2*s3
    subsd %xmm14, %xmm12
    addsd %xmm10, %xmm12      # t1
    mulsd %xmm12, %xmm12
    mulsd .Lconst_13_12(%rip), %xmm12

    # t2 = 3*s2 - 4*s3 + s4
    movsd %xmm8, %xmm14
    addsd %xmm14, %xmm14
    addsd %xmm8, %xmm14       # 3*s2
    movsd %xmm9, %xmm15
    addsd %xmm15, %xmm15
    addsd %xmm15, %xmm15      # 4*s3
    subsd %xmm15, %xmm14
    addsd %xmm10, %xmm14      # t2
    mulsd %xmm14, %xmm14
    mulsd .Lconst_quarter(%rip), %xmm14
    addsd %xmm14, %xmm12      # b3 in xmm12

    # tau = |b1 - b3|
    movsd %xmm5, %xmm14
    subsd %xmm12, %xmm14
    andpd .Labs_mask(%rip), %xmm14

    # c1 = 1 + tau/(b1 + 1e-36)
    movsd %xmm5, %xmm15
    addsd .Lconst_1e_36(%rip), %xmm15
    movsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    addsd .Lconst_1(%rip), %xmm0

    # c2 = 1 + tau/(b2 + 1e-36)
    movsd %xmm11, %xmm15
    addsd .Lconst_1e_36(%rip), %xmm15
    movsd %xmm14, %xmm1
    divsd %xmm15, %xmm1
    addsd .Lconst_1(%rip), %xmm1

    # c3 = 1 + tau/(b3 + 1e-36)
    movsd %xmm12, %xmm15
    addsd .Lconst_1e_36(%rip), %xmm15
    movsd %xmm14, %xmm2
    divsd %xmm15, %xmm2
    addsd .Lconst_1(%rip), %xmm2

    # --- Right face: d = (0.1, 0.6, 0.3) ---
    movsd %xmm0, %xmm3
    mulsd .Lconst_0_1(%rip), %xmm3    # a1
    movsd %xmm1, %xmm4
    mulsd .Lconst_0_6(%rip), %xmm4    # a2
    movsd %xmm2, %xmm5
    mulsd .Lconst_0_3(%rip), %xmm5    # a3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3              # sum

    movsd %xmm0, %xmm6
    mulsd .Lconst_0_1(%rip), %xmm6
    divsd %xmm3, %xmm6              # w1
    movsd %xmm1, %xmm7
    mulsd .Lconst_0_6(%rip), %xmm7
    divsd %xmm3, %xmm7              # w2
    movsd %xmm2, %xmm8
    mulsd .Lconst_0_3(%rip), %xmm8
    divsd %xmm3, %xmm8              # w3

    # r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
    # term1
    movsd -72(%rbp), %xmm9
    addsd %xmm9, %xmm9               # 2*s0
    movsd -64(%rbp), %xmm10
    movsd %xmm10, %xmm12
    mulsd .Lconst_7(%rip), %xmm12
    subsd %xmm12, %xmm9
    movsd -56(%rbp), %xmm10
    movsd %xmm10, %xmm12
    mulsd .Lconst_11(%rip), %xmm12
    addsd %xmm12, %xmm9
    divsd .Lconst_6(%rip), %xmm9
    mulsd %xmm6, %xmm9

    # term2
    movsd -64(%rbp), %xmm10
    movsd %xmm10, %xmm12
    negsd %xmm12                   # -s1
    movsd -56(%rbp), %xmm11
    movsd %xmm11, %xmm14
    mulsd .Lconst_5(%rip), %xmm14   # 5*s2
    addsd %xmm14, %xmm12
    movsd -48(%rbp), %xmm14
    addsd %xmm14, %xmm14           # 2*s3
    addsd %xmm14, %xmm12
    divsd .Lconst_6(%rip), %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm9

    # term3
    movsd -56(%rbp), %xmm10
    addsd %xmm10, %xmm10           # 2*s2
    movsd -48(%rbp), %xmm11
    movsd %xmm11, %xmm14
    mulsd .Lconst_5(%rip), %xmm14   # 5*s3
    addsd %xmm14, %xmm10
    movsd -40(%rbp), %xmm14
    subsd %xmm14, %xmm10           # -s4
    divsd .Lconst_6(%rip), %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm9            # r in xmm9

    # --- Left face: d = (0.3, 0.6, 0.1) ---
    movsd %xmm0, %xmm3
    mulsd .Lconst_0_3(%rip), %xmm3   # a1
    movsd %xmm1, %xmm4
    mulsd .Lconst_0_6(%rip), %xmm4   # a2
    movsd %xmm2, %xmm5
    mulsd .Lconst_0_1(%rip), %xmm5   # a3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3              # sum

    movsd %xmm0, %xmm6
    mulsd .Lconst_0_3(%rip), %xmm6
    divsd %xmm3, %xmm6              # w1
    movsd %xmm1, %xmm7
    mulsd .Lconst_0_6(%rip), %xmm7
    divsd %xmm3, %xmm7              # w2
    movsd %xmm2, %xmm8
    mulsd .Lconst_0_1(%rip), %xmm8
    divsd %xmm3, %xmm8              # w3

    # l = w1*(-s0 + 5*s1 + 2*s2)/6 + w2*(2*s1 + 5*s2 - s3)/6 + w3*(11*s2 - 7*s3 + 2*s4)/6
    # term1
    movsd -72(%rbp), %xmm10
    negsd %xmm10                   # -s0
    movsd -64(%rbp), %xmm11
    movsd %xmm11, %xmm12
    mulsd .Lconst_5(%rip), %xmm12
    addsd %xmm12, %xmm10
    movsd -56(%rbp), %xmm12
    addsd %xmm12, %xmm12           # 2*s2
    addsd %xmm12, %xmm10
    divsd .Lconst_6(%rip), %xmm10
    mulsd %xmm6, %xmm10

    # term2
    movsd -64(%rbp), %xmm11
    addsd %xmm11, %xmm11           # 2*s1
    movsd -56(%rbp), %xmm12
    movsd %xmm12, %xmm14
    mulsd .Lconst_5(%rip), %xmm14   # 5*s2
    addsd %xmm14, %xmm11
    movsd -48(%rbp), %xmm14
    subsd %xmm14, %xmm11           # -s3
    divsd .Lconst_6(%rip), %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10

    # term3
    movsd -56(%rbp), %xmm12
    movsd %xmm12, %xmm14
    mulsd .Lconst_11(%rip), %xmm14  # 11*s2
    movsd -48(%rbp), %xmm15
    movsd %xmm15, %xmm13
    mulsd .Lconst_7(%rip), %xmm13   # 7*s3
    subsd %xmm13, %xmm14
    movsd -40(%rbp), %xmm13
    addsd %xmm13, %xmm13           # 2*s4
    addsd %xmm13, %xmm14
    divsd .Lconst_6(%rip), %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm14, %xmm10           # l in xmm10

    # f = flat[i]
    movsd -24(%rbp), %xmm13

    # r = f*r + (1-f)*s2
    movsd .Lconst_1(%rip), %xmm11
    subsd %xmm13, %xmm11           # 1-f
    movsd %xmm9, %xmm12
    mulsd %xmm13, %xmm12           # f*r
    movsd -56(%rbp), %xmm14       # s2
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm12
    movsd %xmm12, %xmm9

    # l = f*l + (1-f)*s2
    movsd %xmm10, %xmm12
    mulsd %xmm13, %xmm12
    movsd -56(%rbp), %xmm14
    mulsd %xmm11, %xmm14
    addsd %xmm14, %xmm12
    movsd %xmm12, %xmm10

    # if (r - s2)*(s2 - l) <= 0: r = s2; l = s2
    movsd %xmm9, %xmm11
    subsd -56(%rbp), %xmm11       # r - s2
    movsd -56(%rbp), %xmm12
    subsd %xmm10, %xmm12           # s2 - l
    mulsd %xmm12, %xmm11
    xorpd %xmm12, %xmm12
    ucomisd %xmm12, %xmm11
    ja .Lskip_clamp
    movsd -56(%rbp), %xmm9
    movsd -56(%rbp), %xmm10
.Lskip_clamp:

    # Write qp[7*i+v] = r, qm[7*i+v] = l
    movsd %xmm9, (%r8,%rax,8)
    movsd %xmm10, (%rcx,%rax,8)

    inc %r10
    jmp .Lloop_v

.Lloop_i_end:
    # Apply density/pressure floor for qm and qp of cell i
    mov %r9, %rax
    imul $7, %rax

    # qm density
    movsd (%rcx,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rax,8)

    # qm pressure (index 4)
    movsd 32(%rcx,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx,%rax,8)

    # qp density
    movsd (%r8,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)

    # qp pressure
    movsd 32(%r8,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r8,%rax,8)

    inc %r9
    jmp .Lloop_i

.Ldone:
    add $176, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.Lconst_13_12: .double 1.0833333333333333
.Lconst_quarter: .double 0.25
.Lconst_1e_36: .double 1e-36
.Lconst_1: .double 1.0
.Lconst_0_1: .double 0.1
.Lconst_0_3: .double 0.3
.Lconst_0_6: .double 0.6
.Lconst_7: .double 7.0
.Lconst_11: .double 11.0
.Lconst_5: .double 5.0
.Lconst_6: .double 6.0
.Labs_mask: .quad 0x7fffffffffffffff
