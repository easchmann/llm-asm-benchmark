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
    movq %r11, %rax
    subq $112, %rax
    movq %r9, %rcx
    shlq $3, %rcx
    addq %rcx, %rax

    movsd 0(%rax), %xmm0    # s0
    movsd 8(%rax), %xmm1    # s1
    movsd 16(%rax), %xmm2   # s2
    movsd 24(%rax), %xmm3   # s3
    movsd 32(%rax), %xmm4   # s4

    # --- Compute b1, b2, b3 ---
    movsd .L13_12(%rip), %xmm5
    movsd .L1_4(%rip), %xmm6
    movsd .L1e36(%rip), %xmm7

    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm8
    addsd %xmm2, %xmm8
    movsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm5, %xmm8

    movsd %xmm0, %xmm9
    movsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm9, %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm8   # b1 in xmm8

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm1, %xmm9
    addsd %xmm3, %xmm9
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    subsd %xmm10, %xmm9
    mulsd %xmm9, %xmm9
    mulsd %xmm5, %xmm9

    movsd %xmm1, %xmm10
    subsd %xmm3, %xmm10
    mulsd %xmm10, %xmm10
    mulsd %xmm6, %xmm10
    addsd %xmm10, %xmm9   # b2 in xmm9

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm10, %xmm10
    mulsd %xmm5, %xmm10

    movsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    movsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm11, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm11, %xmm10  # b3 in xmm10

    # tau = |b1 - b3|
    movsd %xmm8, %xmm11
    subsd %xmm10, %xmm11
    andpd .Labsmask(%rip), %xmm11

    # c1, c2, c3
    movsd .Lone(%rip), %xmm12

    addsd %xmm7, %xmm8
    movsd %xmm11, %xmm0
    divsd %xmm8, %xmm0
    addsd %xmm12, %xmm0    # c1

    addsd %xmm7, %xmm9
    movsd %xmm11, %xmm1
    divsd %xmm9, %xmm1
    addsd %xmm12, %xmm1    # c2

    addsd %xmm7, %xmm10
    movsd %xmm11, %xmm2
    divsd %xmm10, %xmm2
    addsd %xmm12, %xmm2    # c3

    # ---- Right face weights: 0.1*c1, 0.6*c2, 0.3*c3 ----
    movsd .L0_1(%rip), %xmm3
    movsd .L0_6(%rip), %xmm4
    movsd .L0_3(%rip), %xmm5

    mulsd %xmm3, %xmm0    # wr1
    mulsd %xmm4, %xmm1    # wr2
    mulsd %xmm5, %xmm2    # wr3

    movsd %xmm0, %xmm6
    addsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    divsd %xmm6, %xmm0
    divsd %xmm6, %xmm1
    divsd %xmm6, %xmm2

    # right candidates
    # cr1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14
    movsd %xmm2, %xmm15

    movsd %xmm0, %xmm8
    addsd %xmm0, %xmm8    # 2*s0
    movsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    addsd %xmm1, %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    addsd %xmm9, %xmm8
    movsd .L1_6(%rip), %xmm9
    mulsd %xmm9, %xmm8    # cr1

    # cr2 = (-s1 + 5*s2 + 2*s3)/6
    movsd %xmm13, %xmm0
    movsd %xmm14, %xmm1
    movsd %xmm15, %xmm2
    movsd %xmm1, %xmm9
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    movsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    subsd %xmm9, %xmm10
    movsd .L1_6(%rip), %xmm9
    mulsd %xmm9, %xmm10   # cr2

    # cr3 = (2*s2 + 5*s3 - s4)/6
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9
    movsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm3, %xmm11
    addsd %xmm11, %xmm9
    subsd %xmm4, %xmm9
    movsd .L1_6(%rip), %xmm11
    mulsd %xmm11, %xmm9   # cr3

    # right_val = wr1*cr1 + wr2*cr2 + wr3*cr3
    movsd %xmm0, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm1, %xmm10
    mulsd %xmm10, %xmm10
    addsd %xmm10, %xmm12
    movsd %xmm2, %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm12    # right_val in xmm12

    # ---- Left face weights: 0.3*c1, 0.6*c2, 0.1*c3 ----
    movsd .L0_3(%rip), %xmm3
    movsd .L0_6(%rip), %xmm4
    movsd .L0_1(%rip), %xmm5

    mulsd %xmm3, %xmm0    # wl1
    mulsd %xmm4, %xmm1    # wl2
    mulsd %xmm5, %xmm2    # wl3

    movsd %xmm0, %xmm6
    addsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    divsd %xmm6, %xmm0
    divsd %xmm6, %xmm1
    divsd %xmm6, %xmm2

    # left candidates
    # cl1 = (-s0 + 5*s1 + 2*s2)/6
    movsd %xmm13, %xmm8
    movsd %xmm14, %xmm9
    movsd %xmm15, %xmm10
    movsd %xmm8, %xmm11
    movsd %xmm9, %xmm12
    addsd %xmm9, %xmm12
    addsd %xmm9, %xmm12
    addsd %xmm9, %xmm12
    addsd %xmm9, %xmm12
    addsd %xmm9, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm10, %xmm12
    addsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd .L1_6(%rip), %xmm12
    mulsd %xmm12, %xmm11   # cl1

    # cl2 = (2*s1 + 5*s2 - s3)/6
    movsd %xmm14, %xmm8
    addsd %xmm14, %xmm8
    movsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm3, %xmm8
    movsd .L1_6(%rip), %xmm9
    mulsd %xmm9, %xmm8   # cl2

    # cl3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    addsd %xmm15, %xmm9
    movsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm4, %xmm10
    addsd %xmm4, %xmm10
    addsd %xmm10, %xmm9
    movsd .L1_6(%rip), %xmm10
    mulsd %xmm10, %xmm9   # cl3

    # left_val = wl1*cl1 + wl2*cl2 + wl3*cl3
    movsd %xmm0, %xmm11
    mulsd %xmm11, %xmm11
    movsd %xmm1, %xmm12
    mulsd %xmm8, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm2, %xmm13
    mulsd %xmm9, %xmm13
    addsd %xmm13, %xmm11    # left_val in xmm11

    # Mix with cell value: face = flat_i * face + (1-flat_i)*s2
    movsd %xmm14, %xmm3           # flat_i
    movsd %xmm12, %xmm4           # right_val (from xmm12)
    mulsd %xmm3, %xmm4
    movsd %xmm2, %xmm5            # s2
    movsd .Lone(%rip), %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4     # right_mixed

    movsd %xmm11, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    movsd .Lone(%rip), %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5     # left_mixed

    # If (right - s2)*(s2 - left) <= 0 -> both = s2
    movsd %xmm4, %xmm8
    subsd %xmm2, %xmm8
    movsd %xmm2, %xmm9
    subsd %xmm5, %xmm9
    mulsd %xmm8, %xmm9
    xorpd %xmm8, %xmm8
    movsd %xmm9, %xmm10
    cmpltsd %xmm8, %xmm10        # mask = all 1s if product < 0
    movsd %xmm9, %xmm11
    cmpeqsd %xmm8, %xmm11        # mask if product == 0
    orpd %xmm11, %xmm10          # mask if product <= 0

    movsd %xmm4, %xmm6
    movsd %xmm5, %xmm7
    movsd %xmm2, %xmm8

    # Use SSE conditional move: if mask != 0, set to s2
    movq %xmm10, %rax
    testq %rax, %rax
    jz .Lno_override
    movsd %xmm8, %xmm6
    movsd %xmm8, %xmm7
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
    movsd -8(%rbp), %xmm0
    maxsd %xmm0, %xmm6
    maxsd %xmm0, %xmm7
    jmp .Lstore
.Lnot_density:
    cmpq $4, %r9
    jne .Lstore
    movsd -16(%rbp), %xmm0
    maxsd %xmm0, %xmm6
    maxsd %xmm0, %xmm7
.Lstore:
    movsd %xmm6, (%rax)
    movsd %xmm7, (%rdx)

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
