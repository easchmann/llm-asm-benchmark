.text
.globl spark_weno

# void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)

# Arguments:
# rdi = n
# rsi = q
# rdx = flat
# xmm0 = smalldens
# xmm1 = smallpres
# rcx = qm
# r8  = qp

.align 16
spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $160, %rsp          # local storage for s0..s4, temps

    # Constants: 1e-36, 13/12, 1/4, 0.1, 0.6, 0.3, 1/6 etc.
    # We'll use registers + memory for constants as needed.

    # smalldens and smallpres in xmm14, xmm15 to preserve
    movsd %xmm0, -8(%rbp)   # save smalldens
    movsd %xmm1, -16(%rbp)  # save smallpres

    xor %r9, %r9            # i = 0
.loop_i:
    cmp %rdi, %r9
    jge .done

    # Load flat[i]
    movsd (%rdx,%r9,8), %xmm13

    # For each variable 0..6
    xor %r10, %r10          # v = 0
.loop_v:
    cmp $7, %r10
    jge .loop_i_end

    # Compute cell indices: base = i - 2 + v_offset
    # q layout: q[7*(i+2)+v]
    # We need s0..s4 for cells i-2 .. i+2
    # Starting cell index: (i-2+2)*7+v = i*7+v
    # So s0 = q[7*(i)+v] (i-2)
    # s1 = q[7*(i+1)+v]
    # s2 = q[7*(i+2)+v]
    # s3 = q[7*(i+3)+v]
    # s4 = q[7*(i+4)+v]

    mov %r9, %rax
    imul $7, %rax           # 7*i
    add %r10, %rax          # +v offset

    # s0 = q[rax] (cell i-2)
    movsd (%rsi,%rax,8), %xmm0
    # s1 = q[rax+7]
    movsd 56(%rsi,%rax,8), %xmm1
    # s2 = q[rax+14]
    movsd 112(%rsi,%rax,8), %xmm2
    # s3 = q[rax+21]
    movsd 168(%rsi,%rax,8), %xmm3
    # s4 = q[rax+28]
    movsd 224(%rsi,%rax,8), %xmm4

    # Store s0..s4 to stack for reuse
    movsd %xmm0, -120(%rbp)
    movsd %xmm1, -112(%rbp)
    movsd %xmm2, -104(%rbp)
    movsd %xmm3, -96(%rbp)
    movsd %xmm4, -88(%rbp)

    # Compute b1, b2, b3
    # b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    # b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    # b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2

    # --- b1 ---
    movsd -120(%rbp), %xmm5   # s0
    movsd -112(%rbp), %xmm6   # s1
    movsd -104(%rbp), %xmm7   # s2
    # t1 = s0 - 2*s1 + s2
    movsd %xmm6, %xmm8
    add %xmm6, %xmm8          # 2*s1
    subsd %xmm8, %xmm5        # s0 - 2*s1
    addsd %xmm7, %xmm5        # + s2  => t1
    mulsd %xmm5, %xmm5        # t1^2
    mulsd .const_13_12(%rip), %xmm5   # * 13/12
    # t2 = s0 - 4*s1 + 3*s2
    movsd -120(%rbp), %xmm8
    movsd %xmm6, %xmm9
    add %xmm9, %xmm9
    add %xmm9, %xmm9          # 4*s1
    subsd %xmm9, %xmm8        # s0 - 4*s1
    movsd %xmm7, %xmm9
    add %xmm9, %xmm9
    add %xmm7, %xmm9          # 3*s2
    addsd %xmm9, %xmm8        # + 3*s2 => t2
    mulsd %xmm8, %xmm8
    mulsd .const_quarter(%rip), %xmm8
    addsd %xmm8, %xmm5        # b1 in xmm5

    # --- b2 ---
    movsd -112(%rbp), %xmm8   # s1
    movsd -104(%rbp), %xmm9   # s2
    movsd -96(%rbp), %xmm10   # s3
    # t1 = s1 - 2*s2 + s3
    movsd %xmm8, %xmm11
    movsd %xmm9, %xmm12
    add %xmm12, %xmm12        # 2*s2
    subsd %xmm12, %xmm11
    addsd %xmm10, %xmm11      # t1
    mulsd %xmm11, %xmm11
    mulsd .const_13_12(%rip), %xmm11
    # t2 = s1 - s3
    movsd %xmm8, %xmm12
    subsd %xmm10, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .const_quarter(%rip), %xmm12
    addsd %xmm12, %xmm11      # b2 in xmm11

    # --- b3 ---
    movsd -104(%rbp), %xmm8   # s2
    movsd -96(%rbp), %xmm9    # s3
    movsd -88(%rbp), %xmm10   # s4
    # t1 = s2 - 2*s3 + s4
    movsd %xmm8, %xmm12
    movsd %xmm9, %xmm14
    add %xmm14, %xmm14        # 2*s3
    subsd %xmm14, %xmm12
    addsd %xmm10, %xmm12      # t1
    mulsd %xmm12, %xmm12
    mulsd .const_13_12(%rip), %xmm12
    # t2 = 3*s2 - 4*s3 + s4
    movsd %xmm8, %xmm14
    add %xmm14, %xmm14
    add %xmm8, %xmm14         # 3*s2
    movsd %xmm9, %xmm15
    add %xmm15, %xmm15
    add %xmm15, %xmm15        # 4*s3
    subsd %xmm15, %xmm14
    addsd %xmm10, %xmm14      # t2
    mulsd %xmm14, %xmm14
    mulsd .const_quarter(%rip), %xmm14
    addsd %xmm14, %xmm12      # b3 in xmm12

    # tau = |b1 - b3|
    movsd %xmm5, %xmm14
    subsd %xmm12, %xmm14
    andpd .abs_mask(%rip), %xmm14   # tau

    # ck = 1 + tau/(bk + 1e-36)
    # c1
    movsd %xmm5, %xmm15
    addsd .const_1e_36(%rip), %xmm15
    movsd %xmm14, %xmm0
    divsd %xmm15, %xmm0
    addsd .const_1(%rip), %xmm0     # c1 in xmm0
    # c2
    movsd %xmm11, %xmm15
    addsd .const_1e_36(%rip), %xmm15
    movsd %xmm14, %xmm1
    divsd %xmm15, %xmm1
    addsd .const_1(%rip), %xmm1     # c2 in xmm1
    # c3
    movsd %xmm12, %xmm15
    addsd .const_1e_36(%rip), %xmm15
    movsd %xmm14, %xmm2
    divsd %xmm15, %xmm2
    addsd .const_1(%rip), %xmm2     # c3 in xmm2

    # Right face: d = (0.1,0.6,0.3)
    movsd %xmm0, %xmm3
    mulsd .const_0_1(%rip), %xmm3    # a1
    movsd %xmm1, %xmm4
    mulsd .const_0_6(%rip), %xmm4    # a2
    movsd %xmm2, %xmm5
    mulsd .const_0_3(%rip), %xmm5    # a3
    # sum = a1+a2+a3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3              # sum in xmm3
    # w1 = a1/sum, w2 = a2/sum, w3 = a3/sum
    movsd %xmm0, %xmm6
    mulsd .const_0_1(%rip), %xmm6
    divsd %xmm3, %xmm6              # w1
    movsd %xmm1, %xmm7
    mulsd .const_0_6(%rip), %xmm7
    divsd %xmm3, %xmm7              # w2
    movsd %xmm2, %xmm8
    mulsd .const_0_3(%rip), %xmm8
    divsd %xmm3, %xmm8              # w3

    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    # term1
    movsd -120(%rbp), %xmm9
    add %xmm9, %xmm9               # 2*s0
    movsd -112(%rbp), %xmm10
    movsd %xmm10, %xmm11
    add %xmm11, %xmm11
    add %xmm11, %xmm11
    add %xmm11, %xmm11
    # 7*s1
    movsd %xmm10, %xmm12
    add %xmm12, %xmm12             # 2*s1
    add %xmm12, %xmm12             # 4*s1
    add %xmm10, %xmm12             # 5*s1
    add %xmm12, %xmm12             # 10*s1
    # actually easier: compute 7*s1 directly
    movsd %xmm10, %xmm12
    mulsd .const_7(%rip), %xmm12
    subsd %xmm12, %xmm9
    movsd -104(%rbp), %xmm10
    movsd %xmm10, %xmm12
    mulsd .const_11(%rip), %xmm12
    addsd %xmm12, %xmm9
    divsd .const_6(%rip), %xmm9    # term1 /6
    mulsd %xmm6, %xmm9             # * w1

    # term2
    movsd -112(%rbp), %xmm10
    movsd %xmm10, %xmm12
    negsd %xmm12                   # -s1
    movsd -104(%rbp), %xmm11
    movsd %xmm11, %xmm14
    mulsd .const_5(%rip), %xmm14   # 5*s2
    addsd %xmm14, %xmm12
    movsd -96(%rbp), %xmm14
    add %xmm14, %xmm14             # 2*s3
    addsd %xmm14, %xmm12
    divsd .const_6(%rip), %xmm12
    mulsd %xmm7, %xmm12            # * w2
    addsd %xmm12, %xmm9

    # term3
    movsd -104(%rbp), %xmm10
    add %xmm10, %xmm10             # 2*s2
    movsd -96(%rbp), %xmm11
    movsd %xmm11, %xmm14
    mulsd .const_5(%rip), %xmm14   # 5*s3
    addsd %xmm14, %xmm10
    movsd -88(%rbp), %xmm14
    subsd %xmm14, %xmm10           # - s4
    divsd .const_6(%rip), %xmm10
    mulsd %xmm8, %xmm10            # * w3
    addsd %xmm10, %xmm9            # r in xmm9

    # Left face: d = (0.3,0.6,0.1)
    movsd %xmm0, %xmm3
    mulsd .const_0_3(%rip), %xmm3   # a1
    movsd %xmm1, %xmm4
    mulsd .const_0_6(%rip), %xmm4   # a2
    movsd %xmm2, %xmm5
    mulsd .const_0_1(%rip), %xmm5   # a3
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3              # sum
    movsd %xmm0, %xmm6
    mulsd .const_0_3(%rip), %xmm6
    divsd %xmm3, %xmm6              # w1
    movsd %xmm1, %xmm7
    mulsd .const_0_6(%rip), %xmm7
    divsd %xmm3, %xmm7              # w2
    movsd %xmm2, %xmm8
    mulsd .const_0_1(%rip), %xmm8
    divsd %xmm3, %xmm8              # w3

    # l = w1*(-s0+5*s1+2*s2)/6 + w2*(2*s1+5*s2-s3)/6 + w3*(11*s2-7*s3+2*s4)/6
    # term1
    movsd -120(%rbp), %xmm10
    negsd %xmm10                   # -s0
    movsd -112(%rbp), %xmm11
    movsd %xmm11, %xmm12
    mulsd .const_5(%rip), %xmm12   # 5*s1
    addsd %xmm12, %xmm10
    movsd -104(%rbp), %xmm12
    add %xmm12, %xmm12             # 2*s2
    addsd %xmm12, %xmm10
    divsd .const_6(%rip), %xmm10
    mulsd %xmm6, %xmm10            # * w1

    # term2
    movsd -112(%rbp), %xmm11
    add %xmm11, %xmm11             # 2*s1
    movsd -104(%rbp), %xmm12
    movsd %xmm12, %xmm14
    mulsd .const_5(%rip), %xmm14   # 5*s2
    addsd %xmm14, %xmm11
    movsd -96(%rbp), %xmm14
    subsd %xmm14, %xmm11           # -s3
    divsd .const_6(%rip), %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10

    # term3
    movsd -104(%rbp), %xmm12
    movsd %xmm12, %xmm14
    mulsd .const_11(%rip), %xmm14  # 11*s2
    movsd -96(%rbp), %xmm15
    movsd %xmm15, %xmm13
    mulsd .const_7(%rip), %xmm13   # 7*s3
    subsd %xmm13, %xmm14
    movsd -88(%rbp), %xmm13
    add %xmm13, %xmm13             # 2*s4
    addsd %xmm13, %xmm14
    divsd .const_6(%rip), %xmm14
    mulsd %xmm8, %xmm14
    addsd %xmm14, %xmm10           # l in xmm10

    # f = flat[i]
    movsd (%rdx,%r9,8), %xmm13     # reload flat[i]
    # r = f*r + (1-f)*s2
    movsd .const_1(%rip), %xmm11
    subsd %xmm13, %xmm11           # 1-f
    movsd %xmm9, %xmm12
    mulsd %xmm13, %xmm12           # f*r
    movsd -104(%rbp), %xmm14       # s2
    mulsd %xmm11, %xmm14           # (1-f)*s2
    addsd %xmm14, %xmm12           # r
    movsd %xmm12, %xmm9

    # l = f*l + (1-f)*s2
    movsd %xmm10, %xmm12
    mulsd %xmm13, %xmm12           # f*l
    movsd -104(%rbp), %xmm14
    mulsd %xmm11, %xmm14           # (1-f)*s2
    addsd %xmm14, %xmm12           # l
    movsd %xmm12, %xmm10

    # if (r - s2)*(s2 - l) <= 0: r = s2; l = s2
    movsd %xmm9, %xmm11
    subsd -104(%rbp), %xmm11       # r - s2
    movsd -104(%rbp), %xmm12
    subsd %xmm10, %xmm12           # s2 - l
    mulsd %xmm12, %xmm11           # product
    xorpd %xmm12, %xmm12
    ucomisd %xmm12, %xmm11
    ja .skip_clamp
    movsd -104(%rbp), %xmm9        # r = s2
    movsd -104(%rbp), %xmm10       # l = s2
.skip_clamp:

    # Write qp[7*i+v] = r, qm[7*i+v] = l
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    movsd %xmm9, (%r8,%rax,8)      # qp
    movsd %xmm10, (%rcx,%rax,8)    # qm

    inc %r10
    jmp .loop_v

.loop_i_end:
    # After all 7 variables, apply density/pressure floor for qm and qp of cell i
    # qm density = max(qm_density, smalldens)
    # qm pressure = max(qm_pressure, smallpres)
    # Same for qp

    mov %r9, %rax
    imul $7, %rax   # 7*i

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
    jmp .loop_i

.done:
    add $160, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.const_13_12: .double 1.0833333333333333
.const_quarter: .double 0.25
.const_1e_36: .double 1e-36
.const_1: .double 1.0
.const_0_1: .double 0.1
.const_0_3: .double 0.3
.const_0_6: .double 0.6
.const_7: .double 7.0
.const_11: .double 11.0
.const_5: .double 5.0
.const_6: .double 6.0
.abs_mask: .quad 0x7fffffffffffffff
