    .text
    .globl spark_weno

# void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)
# rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    subq $64, %rsp

    movq %rdi, %r12          # n
    movq %rsi, %r13          # q
    movq %rdx, %r14          # flat
    movq %rcx, %r15          # qm
    movq %r8, %rbx           # qp

    vmovsd %xmm0, -8(%rbp)   # smalldens
    vmovsd %xmm1, -16(%rbp)  # smallpres

    xorl %edi, %edi          # i = 0

.Lcell_loop:
    cmpq %r12, %rdi
    jge .Lend

    # q offset for cell i: 56*i + q
    imulq $56, %rdi, %r10
    movq %r13, %r11
    addq %r10, %r11          # r11 = &q[7*(i+2)] - 2*56

    # flat[i]
    movsd (%r14,%rdi,8), %xmm14   # flat_i

    xorl %r9d, %r9d          # variable v = 0..6

.Lvar_loop:
    cmpl $7, %r9d
    jge .Lvar_done

    # load s0..s4 for variable v
    # s0 = q[7*(i-2)+v], etc.
    movq %r11, %rax
    subq $112, %rax
    movq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rax

    vmovsd 0(%rax), %xmm0    # s0
    vmovsd 8(%rax), %xmm1    # s1
    vmovsd 16(%rax), %xmm2   # s2
    vmovsd 24(%rax), %xmm3   # s3
    vmovsd 32(%rax), %xmm4   # s4

    # --- Compute b1, b2, b3 ---
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    vmovsd .L13_12(%rip), %xmm5
    vmovsd .L1_4(%rip), %xmm6
    vmovsd .L1e36(%rip), %xmm7

    # t1 = s0 - 2*s1 + s2
    vmovsd %xmm0, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vmovsd %xmm1, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd %xmm5, %xmm8, %xmm8

    # t2 = s0 - 4*s1 + 3*s2
    vmovsd %xmm0, %xmm9
    vmovsd %xmm1, %xmm10
    vaddsd %xmm1, %xmm10, %xmm10
    vaddsd %xmm1, %xmm10, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vmovsd %xmm2, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd %xmm6, %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8   # b1 in xmm8

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    vmovsd %xmm1, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vmovsd %xmm2, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd %xmm5, %xmm9, %xmm9

    vmovsd %xmm1, %xmm10
    vsubsd %xmm3, %xmm10, %xmm10
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd %xmm6, %xmm10, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9   # b2 in xmm9

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    vmovsd %xmm2, %xmm10
    vaddsd %xmm4, %xmm10, %xmm10
    vmovsd %xmm3, %xmm11
    vaddsd %xmm3, %xmm11, %xmm11
    vsubsd %xmm11, %xmm10, %xmm10
    vmulsd %xmm10, %xmm10, %xmm10
    vmulsd %xmm5, %xmm10, %xmm10

    vmovsd %xmm2, %xmm11
    vaddsd %xmm2, %xmm11, %xmm11
    vaddsd %xmm2, %xmm11, %xmm11
    vmovsd %xmm3, %xmm12
    vaddsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm3, %xmm12, %xmm12
    vaddsd %xmm3, %xmm12, %xmm12
    vsubsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm4, %xmm11, %xmm11
    vmulsd %xmm11, %xmm11, %xmm11
    vmulsd %xmm6, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10  # b3 in xmm10

    # tau = |b1 - b3|
    vmovsd %xmm8, %xmm11
    vsubsd %xmm10, %xmm11, %xmm11
    vandpd .Labsmask(%rip), %xmm11, %xmm11

    # c1, c2, c3
    vmovsd .Lone(%rip), %xmm12

    vaddsd %xmm7, %xmm8, %xmm0
    vdivsd %xmm0, %xmm11, %xmm0
    vaddsd %xmm12, %xmm0, %xmm0    # c1

    vaddsd %xmm7, %xmm9, %xmm1
    vdivsd %xmm1, %xmm11, %xmm1
    vaddsd %xmm12, %xmm1, %xmm1    # c2

    vaddsd %xmm7, %xmm10, %xmm2
    vdivsd %xmm2, %xmm11, %xmm2
    vaddsd %xmm12, %xmm2, %xmm2    # c3

    # ---- Right face weights: 0.1*c1, 0.6*c2, 0.3*c3 ----
    vmovsd .L0_1(%rip), %xmm3
    vmovsd .L0_6(%rip), %xmm4
    vmovsd .L0_3(%rip), %xmm5

    vmulsd %xmm3, %xmm0, %xmm0    # wr1
    vmulsd %xmm4, %xmm1, %xmm1    # wr2
    vmulsd %xmm5, %xmm2, %xmm2    # wr3

    # normalize right weights
    vaddsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vdivsd %xmm3, %xmm0, %xmm0
    vdivsd %xmm3, %xmm1, %xmm1
    vdivsd %xmm3, %xmm2, %xmm2

    # right candidates
    # cr1 = (2*s0 - 7*s1 + 11*s2)/6
    vmovsd %xmm0, %xmm13
    vmovsd %xmm1, %xmm14
    vmovsd %xmm2, %xmm15

    vmovsd %xmm0, %xmm8
    vaddsd %xmm0, %xmm8, %xmm8    # 2*s0
    vmovsd %xmm1, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm1, %xmm9, %xmm9
    vsubsd %xmm9, %xmm8, %xmm8
    vmovsd %xmm2, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmovsd .L1_6(%rip), %xmm9
    vmulsd %xmm9, %xmm8, %xmm8    # cr1

    # cr2 = (-s1 + 5*s2 + 2*s3)/6
    vmovsd %xmm13, %xmm0
    vmovsd %xmm14, %xmm1
    vmovsd %xmm15, %xmm2
    vmovsd %xmm1, %xmm9
    vmovsd %xmm2, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vmovsd %xmm3, %xmm11
    vaddsd %xmm3, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    vsubsd %xmm9, %xmm10, %xmm10
    vmovsd .L1_6(%rip), %xmm9
    vmulsd %xmm9, %xmm10, %xmm10   # cr2

    # cr3 = (2*s2 + 5*s3 - s4)/6
    vmovsd %xmm2, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9
    vmovsd %xmm3, %xmm11
    vaddsd %xmm3, %xmm11, %xmm11
    vaddsd %xmm3, %xmm11, %xmm11
    vaddsd %xmm3, %xmm11, %xmm11
    vaddsd %xmm3, %xmm11, %xmm11
    vaddsd %xmm3, %xmm11, %xmm11
    vaddsd %xmm11, %xmm9, %xmm11
    vsubsd %xmm4, %xmm11, %xmm11
    vmovsd .L1_6(%rip), %xmm9
    vmulsd %xmm9, %xmm11, %xmm11   # cr3

    # right_val = wr1*cr1 + wr2*cr2 + wr3*cr3
    vmovsd %xmm0, %xmm12
    vmulsd %xmm8, %xmm12, %xmm12
    vmulsd %xmm1, %xmm10, %xmm10
    vaddsd %xmm10, %xmm12, %xmm12
    vmulsd %xmm2, %xmm11, %xmm11
    vaddsd %xmm11, %xmm12, %xmm12    # right_val in xmm12

    # ---- Left face weights: 0.3*c1, 0.6*c2, 0.1*c3 ----
    vmovsd .L0_3(%rip), %xmm3
    vmovsd .L0_6(%rip), %xmm4
    vmovsd .L0_1(%rip), %xmm5

    vmulsd %xmm3, %xmm0, %xmm0
    vmulsd %xmm4, %xmm1, %xmm1
    vmulsd %xmm5, %xmm2, %xmm2

    # normalize left weights
    vaddsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vdivsd %xmm3, %xmm0, %xmm0
    vdivsd %xmm3, %xmm1, %xmm1
    vdivsd %xmm3, %xmm2, %xmm2

    # left candidates
    # cl1 = (-s0 + 5*s1 + 2*s2)/6
    vmovsd %xmm13, %xmm8
    vmovsd %xmm14, %xmm9
    vmovsd %xmm15, %xmm10
    vmovsd %xmm8, %xmm11
    vmovsd %xmm9, %xmm12
    vaddsd %xmm9, %xmm12, %xmm12
    vaddsd %xmm9, %xmm12, %xmm12
    vaddsd %xmm9, %xmm12, %xmm12
    vaddsd %xmm9, %xmm12, %xmm12
    vaddsd %xmm9, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmovsd %xmm10, %xmm12
    vaddsd %xmm10, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmovsd .L1_6(%rip), %xmm12
    vmulsd %xmm12, %xmm11, %xmm11   # cl1

    # cl2 = (2*s1 + 5*s2 - s3)/6
    vmovsd %xmm14, %xmm12
    vaddsd %xmm14, %xmm12, %xmm12
    vmovsd %xmm15, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    vsubsd %xmm3, %xmm12, %xmm12
    vmovsd .L1_6(%rip), %xmm13
    vmulsd %xmm13, %xmm12, %xmm12   # cl2

    # cl3 = (11*s2 - 7*s3 + 2*s4)/6
    vmovsd %xmm15, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vmovsd %xmm3, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vaddsd %xmm3, %xmm14, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vmovsd %xmm4, %xmm14
    vaddsd %xmm4, %xmm14, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmovsd .L1_6(%rip), %xmm14
    vmulsd %xmm14, %xmm13, %xmm13   # cl3

    # left_val = wl1*cl1 + wl2*cl2 + wl3*cl3
    vmovsd %xmm0, %xmm15
    vmulsd %xmm11, %xmm15, %xmm15
    vmulsd %xmm1, %xmm12, %xmm12
    vaddsd %xmm12, %xmm15, %xmm15
    vmulsd %xmm2, %xmm13, %xmm13
    vaddsd %xmm13, %xmm15, %xmm15    # left_val in xmm15

    # Mix with cell value: face = flat_i * face + (1-flat_i)*s2
    vmovsd %xmm14, %xmm3           # flat_i
    vmovsd %xmm12, %xmm4           # right_val
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm2, %xmm5            # s2
    vmovsd .Lone(%rip), %xmm6
    vsubsd %xmm3, %xmm6, %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4     # right_mixed

    vmovsd %xmm15, %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm2, %xmm6
    vmovsd .Lone(%rip), %xmm7
    vsubsd %xmm3, %xmm7, %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5     # left_mixed

    # If (right - s2)*(s2 - left) <= 0 -> both = s2
    vmovsd %xmm4, %xmm8
    vsubsd %xmm2, %xmm8, %xmm8
    vsubsd %xmm5, %xmm2, %xmm9
    vmulsd %xmm8, %xmm9, %xmm8
    vxorpd %xmm9, %xmm9, %xmm9
    vcmplesd %xmm8, %xmm9, %xmm9    # mask = all 1s if product <= 0

    vmovsd %xmm4, %xmm6
    vmovsd %xmm5, %xmm7
    vmovsd %xmm2, %xmm8

    vtestpd %xmm9, %xmm9
    jz .Lno_override
    vmovsd %xmm8, %xmm6
    vmovsd %xmm8, %xmm7
.Lno_override:

    # Store to qm and qp
    movq %r15, %rax
    imulq $56, %rdi, %rcx
    addq %rcx, %rax
    movq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rax

    movq %rbx, %rdx
    addq %rcx, %rdx

    # Apply small limits for density (v=0) and pressure (v=4)
    cmpq $0, %r9
    jne .Lnot_density
    vmovsd -8(%rbp), %xmm0
    vmaxsd %xmm0, %xmm6, %xmm6
    vmaxsd %xmm0, %xmm7, %xmm7
    jmp .Lstore
.Lnot_density:
    cmpq $4, %r9
    jne .Lstore
    vmovsd -16(%rbp), %xmm0
    vmaxsd %xmm0, %xmm6, %xmm6
    vmaxsd %xmm0, %xmm7, %xmm7
.Lstore:
    vmovsd %xmm6, (%rax)
    vmovsd %xmm7, (%rdx)

    incq %r9
    jmp .Lvar_loop

.Lvar_done:
    incq %rdi
    jmp .Lcell_loop

.Lend:
    addq $64, %rsp
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.section .rodata
.L13_12: .double 1.0833333333333333
.L1_4:   .double 0.25
.L1e36:  .double 1e-36
.Lone:   .double 1.0
.L0_1:   .double 0.1
.L0_6:   .double 0.6
.L0_3:   .double 0.3
.L1_6:   .double 0.16666666666666666
.Labsmask: .octa 0x7fffffffffffffff

.end
