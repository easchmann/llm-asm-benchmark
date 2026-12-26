.text
.globl spark_weno
spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # rdi=n, rsi=q, rdx=flat, rcx=qm, r8=smallpres, r9=qp (but floats in xmm)
    # Actually SysV: rdi, rsi, rdx, rcx, r8, r9
    # We have: rdi=n, rsi=q, rdx=flat, rcx=qm, r8=smallpres? No, smallpres is float -> xmm1
    # Let's assign: rdi=n, rsi=q, rdx=flat, rcx=qm, r8=qp, r9=unused
    # But float args: smalldens=xmm0, smallpres=xmm1

    movq %rdi, %r10          # n
    movq %rsi, %r11          # q
    movq %rdx, %r12          # flat
    movq %rcx, %r13          # qm
    movq %r8, 0(%rsp)        # qp (r8 is 5th integer arg = qp)
    movsd %xmm0, 8(%rsp)     # smalldens
    movsd %xmm1, 16(%rsp)    # smallpres

    # Broadcast constants
    vbroadcastsd .Lc_13_12(%rip), %ymm14
    vbroadcastsd .Lc_1_4(%rip), %ymm13
    vbroadcastsd .Lc_1e_36(%rip), %ymm12
    vbroadcastsd .Lc_one(%rip), %ymm11
    vbroadcastsd .Lc_1_over_6(%rip), %ymm10

    vbroadcastsd .Lc_d1r(%rip), %ymm7
    vbroadcastsd .Lc_d2r(%rip), %ymm6
    vbroadcastsd .Lc_d3r(%rip), %ymm5
    vbroadcastsd .Lc_d1l(%rip), %ymm4
    vbroadcastsd .Lc_d2l(%rip), %ymm3
    vbroadcastsd .Lc_d3l(%rip), %ymm2

    xorl %r14d, %r14d        # i = 0
.Lloop_i:
    cmpq %r10, %r14
    jge .Ldone

    movq (%r12, %r14, 8), %rax
    movq %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0       # f

    # q base for cell i: q + 56*(i+2)
    movq %r14, %rax
    imulq $56, %rax, %rax
    addq %r11, %rax                  # rax = &q[7*(i+2)]

    xorl %ebx, %ebx                  # v = 0
.Lloop_v:
    cmpl $7, %ebx
    jge .Lnext_i

    movq %rbx, %rcx
    shlq $3, %rcx                    # v*8

    # Load s0..s4
    leaq -112(%rax,%rcx), %rdx
    vmovsd (%rdx), %xmm1             # s0
    leaq -56(%rax,%rcx), %rdx
    vmovsd (%rdx), %xmm2             # s1
    leaq (%rax,%rcx), %rdx
    vmovsd (%rdx), %xmm3             # s2
    leaq 56(%rax,%rcx), %rdx
    vmovsd (%rdx), %xmm4             # s3
    leaq 112(%rax,%rcx), %rdx
    vmovsd (%rdx), %xmm5             # s4

    # Compute b1
    movsd %xmm1, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6               # p1 = s0-2s1+s2
    mulsd %xmm6, %xmm6
    mulsd %xmm14, %xmm6              # 13/12*p1^2

    movsd %xmm1, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7               # s0+3s2
    movsd %xmm2, %xmm15
    addsd %xmm2, %xmm15
    addsd %xmm2, %xmm15
    addsd %xmm2, %xmm15              # 4*s1
    subsd %xmm15, %xmm7              # q1 = s0-4s1+3s2
    mulsd %xmm7, %xmm7
    mulsd %xmm13, %xmm7
    addsd %xmm6, %xmm7               # b1

    # Compute b2
    movsd %xmm2, %xmm6
    addsd %xmm4, %xmm6
    subsd %xmm3, %xmm6
    subsd %xmm3, %xmm6               # p2 = s1-2s2+s3
    mulsd %xmm6, %xmm6
    mulsd %xmm14, %xmm6              # 13/12*p2^2

    movsd %xmm2, %xmm15
    subsd %xmm4, %xmm15              # q2 = s1-s3
    mulsd %xmm15, %xmm15
    mulsd %xmm13, %xmm15
    addsd %xmm6, %xmm15              # b2

    # Compute b3
    movsd %xmm3, %xmm6
    addsd %xmm5, %xmm6
    subsd %xmm4, %xmm6
    subsd %xmm4, %xmm6               # p3 = s2-2s3+s4
    mulsd %xmm6, %xmm6
    mulsd %xmm14, %xmm6              # 13/12*p3^2

    movsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14              # 3*s2
    addsd %xmm5, %xmm14              # 3*s2+s4
    movsd %xmm4, %xmm13
    addsd %xmm4, %xmm13
    addsd %xmm4, %xmm13
    addsd %xmm4, %xmm13              # 4*s3
    subsd %xmm13, %xmm14             # q3 = 3s2-4s3+s4
    mulsd %xmm14, %xmm14
    mulsd .Lc_1_4(%rip), %xmm14
    addsd %xmm6, %xmm14              # b3

    # tau = |b1-b3|
    movsd %xmm7, %xmm15
    subsd %xmm14, %xmm15
    andpd .Lc_abs_mask(%rip), %xmm15 # tau

    # Store b1,b2,b3
    movsd %xmm7, 24(%rsp)
    movsd %xmm15, 32(%rsp)   # b2
    movsd %xmm14, 40(%rsp)   # b3
    movsd %xmm15, 48(%rsp)   # tau

    # c1
    movsd %xmm7, %xmm6
    addsd %xmm12, %xmm6
    movsd %xmm15, %xmm7
    divsd %xmm6, %xmm7
    addsd %xmm11, %xmm7      # c1

    # c2
    movsd 32(%rsp), %xmm6
    addsd %xmm12, %xmm6
    movsd %xmm15, %xmm14
    divsd %xmm6, %xmm14
    addsd %xmm11, %xmm14     # c2

    # c3
    movsd 40(%rsp), %xmm6
    addsd %xmm12, %xmm6
    movsd %xmm15, %xmm13
    divsd %xmm6, %xmm13
    addsd %xmm11, %xmm13     # c3

    # Right face weights
    movsd %xmm7, %xmm6       # c1
    mulsd %xmm7, %xmm6       # 0.1*c1? No, xmm6 is c1, need a1 = 0.1*c1
    # Use scalar: a1 = 0.1*c1
    movsd %xmm7, %xmm0
    mulsd .Lc_d1r(%rip), %xmm0   # a1
    movsd %xmm14, %xmm1
    mulsd .Lc_d2r(%rip), %xmm1   # a2
    movsd %xmm13, %xmm2
    mulsd .Lc_d3r(%rip), %xmm2   # a3

    # sum = a1+a2+a3
    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    # w1=a1/sum, w2=a2/sum, w3=a3/sum
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    divsd %xmm3, %xmm6

    # r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    movsd %xmm1, %xmm7
    addsd %xmm1, %xmm7       # 2s0
    movsd %xmm2, %xmm15
    addsd %xmm2, %xmm15      # 2s1
    addsd %xmm2, %xmm15
    addsd %xmm2, %xmm15
    addsd %xmm2, %xmm15
    addsd %xmm2, %xmm15
    addsd %xmm2, %xmm15      # 7s1
    subsd %xmm15, %xmm7      # 2s0-7s1
    movsd %xmm3, %xmm15
    addsd %xmm3, %xmm15      # 2s2
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15      # 11s2
    addsd %xmm7, %xmm15      # 2s0-7s1+11s2
    mulsd %xmm10, %xmm15     # /6
    mulsd %xmm4, %xmm15      # *w1

    movsd %xmm2, %xmm7       # -s1
    movsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14      # 5s2
    addsd %xmm4, %xmm14
    addsd %xmm4, %xmm14      # 2s3
    addsd %xmm7, %xmm14      # -s1+5s2+2s3
    mulsd %xmm10, %xmm14
    mulsd %xmm5, %xmm14
    addsd %xmm15, %xmm14

    movsd %xmm3, %xmm7
    addsd %xmm3, %xmm7       # 2s2
    movsd %xmm4, %xmm15
    addsd %xmm4, %xmm15
    addsd %xmm4, %xmm15
    addsd %xmm4, %xmm15
    addsd %xmm4, %xmm15      # 5s3
    addsd %xmm7, %xmm15      # 2s2+5s3
    subsd %xmm5, %xmm15      # -s4
    mulsd %xmm10, %xmm15
    mulsd %xmm6, %xmm15
    addsd %xmm14, %xmm15     # r

    # Left face weights (d1,d2,d3) = (0.3,0.6,0.1)
    movsd %xmm7, %xmm0
    mulsd .Lc_d1l(%rip), %xmm0   # a1l
    movsd %xmm14, %xmm1
    mulsd .Lc_d2l(%rip), %xmm1   # a2l
    movsd %xmm13, %xmm2
    mulsd .Lc_d3l(%rip), %xmm2   # a3l

    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    divsd %xmm3, %xmm6

    # l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    movsd %xmm1, %xmm7       # -s0
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14      # 5s1
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14      # 2s2
    addsd %xmm7, %xmm14      # -s0+5s1+2s2
    mulsd %xmm10, %xmm14
    mulsd %xmm4, %xmm14

    movsd %xmm2, %xmm7
    addsd %xmm2, %xmm7       # 2s1
    movsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15
    addsd %xmm3, %xmm15      # 5s2
    addsd %xmm7, %xmm15      # 2s1+5s2
    subsd %xmm4, %xmm15      # -s3
    mulsd %xmm10, %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm14, %xmm15

    movsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7      # 11s2
    movsd %xmm4, %xmm14
    addsd %xmm4, %xmm14
    addsd %xmm4, %xmm14
    addsd %xmm4, %xmm14
    addsd %xmm4, %xmm14
    addsd %xmm4, %xmm14
    addsd %xmm4, %xmm14      # 7s3
    subsd %xmm14, %xmm7      # 11s2-7s3
    movsd %xmm5, %xmm14
    addsd %xmm5, %xmm14      # 2s4
    addsd %xmm7, %xmm14
    mulsd %xmm10, %xmm14
    mulsd %xmm6, %xmm14
    addsd %xmm15, %xmm14     # l

    # Apply flattening: r = f*r + (1-f)*s2, l = f*l + (1-f)*s2
    movsd %xmm0, %xmm7       # f
    movsd %xmm15, %xmm6      # r
    mulsd %xmm7, %xmm6       # f*r
    movsd %xmm3, %xmm15      # s2
    movsd %xmm11, %xmm13
    subsd %xmm7, %xmm13      # 1-f
    mulsd %xmm15, %xmm13     # (1-f)*s2
    addsd %xmm6, %xmm13      # r_final
    movsd %xmm13, %xmm6      # save r

    movsd %xmm14, %xmm7      # l
    mulsd %xmm0, %xmm7       # f*l (xmm0 still f)
    movsd %xmm15, %xmm14     # s2
    movsd %xmm11, %xmm13
    subsd %xmm0, %xmm13      # 1-f
    mulsd %xmm14, %xmm13     # (1-f)*s2
    addsd %xmm7, %xmm13      # l_final

    # Check (r-s2)*(s2-l) <= 0
    movsd %xmm6, %xmm7       # r
    subsd %xmm15, %xmm7      # r-s2
    movsd %xmm15, %xmm14     # s2
    subsd %xmm13, %xmm14     # s2-l
    mulsd %xmm7, %xmm14
    xorps %xmm9, %xmm9       # zero
    comisd %xmm9, %xmm14
    ja .Lskip_flat        # if >0, skip resetting
    
    movsd %xmm15, %xmm6      # r = s2
    movsd %xmm15, %xmm13     # l = s2
.Lskip_flat:

    # Store qp and qm
    movq 0(%rsp), %r8        # qp
    movq %r14, %r9
    imulq $56, %r9, %r9
    addq %r8, %r9
    addq %rcx, %r9
    movsd %xmm6, (%r9)       # qp[7*i+v] = r

    movq %r13, %r8           # qm
    imulq $56, %r14, %r9
    addq %r8, %r9
    addq %rcx, %r9
    movsd %xmm13, (%r9)      # qm[7*i+v] = l

    incq %rbx
    jmp .Lloop_v

.Lnext_i:
    # After processing all 7 variables for cell i, apply density/pressure clamps
    # Density is v=0, pressure is v=4
    movq %r13, %r8           # qm
    imulq $56, %r14, %r9
    addq %r8, %r9
    movsd 8(%rsp), %xmm0     # smalldens
    movsd (%r9), %xmm1       # qm density
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    movsd 16(%rsp), %xmm0    # smallpres
    movsd 32(%r9), %xmm1     # qm pressure
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9)

    movq 0(%rsp), %r8        # qp
    imulq $56, %r14, %r9
    addq %r8, %r9
    movsd 8(%rsp), %xmm0     # smalldens
    movsd (%r9), %xmm1       # qp density
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    movsd 16(%rsp), %xmm0    # smallpres
    movsd 32(%r9), %xmm1     # qp pressure
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9)

    incq %r14
    jmp .Lloop_i

.Ldone:
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lc_13_12: .double 1.0833333333333333
.Lc_1_4:   .double 0.25
.Lc_1e_36: .double 1e-36
.Lc_one:   .double 1.0
.Lc_abs_mask: .quad 0x7fffffffffffffff
.Lc_d1r: .double 0.1
.Lc_d2r: .double 0.6
.Lc_d3r: .double 0.3
.Lc_d1l: .double 0.3
.Lc_d2l: .double 0.6
.Lc_d3l: .double 0.1
.Lc_1_over_6: .double 0.16666666666666666
