# spark_weno.S
# void spark_weno(long n, const double *q, const double *flat, double smalldens,
#                  double smallpres, double *qm, double *qp)
#
# SysV AMD64 args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
#                  rcx=qm, r8=qp

    .text
    .globl spark_weno
    .type spark_weno,@function

spark_weno:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp
    # stack scratch:
    # [rsp+0]  flat[i]
    # [rsp+8]  1 - flat[i]
    # [rsp+16] right face raw (scratch)
    # [rsp+24] left  face raw (scratch)
    # [rsp+32] s2 copy (scratch)

    movsd   %xmm0, %xmm14        # smalldens, preserved whole function
    movsd   %xmm1, %xmm15        # smallpres, preserved whole function

    testq   %rdi, %rdi
    jle     .Lfn_done

    movq    %rdi, %r13            # n
    movq    %rsi, %r9             # q
    movq    %rdx, %r10            # flat
    movq    %rcx, %r11            # qm
    movq    %r8,  %rbx            # qp

    xorq    %r12, %r12            # i = 0

.Lcell_loop:
    movq    %r12, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    addq    %r9, %rax             # rax = base ptr cell i, variable 0 (this is s2 base for v=0)

    movq    %r12, %r14
    imulq   $56, %r14, %r14
    leaq    (%r11,%r14), %r15     # qm cell base
    leaq    (%rbx,%r14), %r14     # qp cell base

    movsd   (%r10,%r12,8), %xmm9
    movsd   %xmm9, (%rsp)         # flat[i]
    movsd   .Lone(%rip), %xmm8
    subsd   %xmm9, %xmm8
    movsd   %xmm8, 8(%rsp)        # 1-flat[i]

    xorq    %rcx, %rcx            # v = 0

.Lvar_loop:
    leaq    (%rax,%rcx,8), %rdi        # &s2 for variable v

    movsd   -112(%rdi), %xmm0          # s0
    movsd   -56(%rdi), %xmm1           # s1
    movsd   (%rdi), %xmm2              # s2
    movsd   56(%rdi), %xmm3            # s3
    movsd   112(%rdi), %xmm4           # s4
    movsd   %xmm2, 32(%rsp)            # durable s2 copy

    # ---- b1 ----
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc13_12(%rip), %xmm5
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1_4(%rip), %xmm6
    addsd   %xmm6, %xmm5                # xmm5 = b1

    # ---- b2 ----
    movsd   %xmm1, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc13_12(%rip), %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1_4(%rip), %xmm7
    addsd   %xmm7, %xmm6                 # xmm6 = b2

    # ---- b3 ----
    movsd   %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7
    movsd   %xmm2, %xmm10
    mulsd   .Lc3(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lc4(%rip), %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm4, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lc1_4(%rip), %xmm10
    addsd   %xmm10, %xmm7                 # xmm7 = b3

    # tau = |b1-b3|
    movsd   %xmm5, %xmm10
    subsd   %xmm7, %xmm10
    andpd   .Labs_mask(%rip), %xmm10      # xmm10 = tau

    # c1,c2,c3
    movsd   %xmm5, %xmm11
    addsd   .Leps(%rip), %xmm11
    movsd   %xmm10, %xmm12
    divsd   %xmm11, %xmm12
    addsd   .Lone(%rip), %xmm12           # xmm12 = c1

    movsd   %xmm6, %xmm11
    addsd   .Leps(%rip), %xmm11
    movsd   %xmm10, %xmm13
    divsd   %xmm11, %xmm13
    addsd   .Lone(%rip), %xmm13           # xmm13 = c2

    movsd   %xmm7, %xmm11
    addsd   .Leps(%rip), %xmm11
    divsd   %xmm11, %xmm10
    addsd   .Lone(%rip), %xmm10           # xmm10 = c3

    # xmm0..4 = s0..s4 (unchanged so far); xmm12=c1,xmm13=c2,xmm10=c3

    # ================= RIGHT FACE =================
    movsd   %xmm12, %xmm5
    mulsd   .Lc0_1(%rip), %xmm5            # w1 = 0.1*c1
    movsd   %xmm13, %xmm6
    mulsd   .Lc0_6(%rip), %xmm6            # w2 = 0.6*c2
    movsd   %xmm10, %xmm7
    mulsd   .Lc0_3(%rip), %xmm7            # w3 = 0.3*c3

    movsd   %xmm5, %xmm11
    addsd   %xmm6, %xmm11
    addsd   %xmm7, %xmm11                  # sumR
    movsd   %xmm11, 16(%rsp)               # stash sumR

    movsd   %xmm0, %xmm8
    mulsd   .Lc2(%rip), %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .Lc7(%rip), %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lc11(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   .Lc1_6(%rip), %xmm8            # r1
    mulsd   %xmm5, %xmm8                   # w1*r1 -> accumulator

    movsd   %xmm1, %xmm9
    xorpd   .Lsign_mask(%rip), %xmm9       # -s1
    movsd   %xmm2, %xmm11
    mulsd   .Lc5(%rip), %xmm11
    addsd   %xmm11, %xmm9
    movsd   %xmm3, %xmm11
    mulsd   .Lc2(%rip), %xmm11
    addsd   %xmm11, %xmm9                  # r2*6
    mulsd   .Lc1_6(%rip), %xmm9            # r2
    mulsd   %xmm6, %xmm9                   # w2*r2
    addsd   %xmm9, %xmm8

    movsd   %xmm2, %xmm9
    mulsd   .Lc2(%rip), %xmm9
    movsd   %xmm3, %xmm11
    mulsd   .Lc5(%rip), %xmm11
    addsd   %xmm11, %xmm9
    subsd   %xmm4, %xmm9                   # r3*6
    mulsd   .Lc1_6(%rip), %xmm9            # r3
    mulsd   %xmm7, %xmm9                   # w3*r3
    addsd   %xmm9, %xmm8                   # xmm8 = weighted sum numerator

    movsd   16(%rsp), %xmm11               # sumR
    divsd   %xmm11, %xmm8                  # xmm8 = right face raw
    movsd   %xmm8, 16(%rsp)                # store

    # ================= LEFT FACE =================
    movsd   %xmm12, %xmm5
    mulsd   .Lc0_3(%rip), %xmm5            # w1 = 0.3*c1
    movsd   %xmm13, %xmm6
    mulsd   .Lc0_6(%rip), %xmm6            # w2 = 0.6*c2
    movsd   %xmm10, %xmm7
    mulsd   .Lc0_1(%rip), %xmm7            # w3 = 0.1*c3

    movsd   %xmm5, %xmm11
    addsd   %xmm6, %xmm11
    addsd   %xmm7, %xmm11                  # sumL
    movsd   %xmm11, 24(%rsp)

    movsd   %xmm0, %xmm8
    xorpd   .Lsign_mask(%rip), %xmm8       # -s0
    movsd   %xmm1, %xmm9
    mulsd   .Lc5(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   .Lc2(%rip), %xmm9
    addsd   %xmm9, %xmm8                   # l1*6
    mulsd   .Lc1_6(%rip), %xmm8            # l1
    mulsd   %xmm5, %xmm8                   # w1*l1 -> accumulator

    movsd   %xmm1, %xmm9
    mulsd   .Lc2(%rip), %xmm9
    movsd   %xmm2, %xmm11
    mulsd   .Lc5(%rip), %xmm11
    addsd   %xmm11, %xmm9
    subsd   %xmm3, %xmm9                   # l2*6
    mulsd   .Lc1_6(%rip), %xmm9            # l2
    mulsd   %xmm6, %xmm9                   # w2*l2
    addsd   %xmm9, %xmm8

    movsd   %xmm2, %xmm9
    mulsd   .Lc11(%rip), %xmm9
    movsd   %xmm3, %xmm11
    mulsd   .Lc7(%rip), %xmm11
    subsd   %xmm11, %xmm9
    movsd   %xmm4, %xmm11
    mulsd   .Lc2(%rip), %xmm11
    addsd   %xmm11, %xmm9                  # l3*6
    mulsd   .Lc1_6(%rip), %xmm9            # l3
    mulsd   %xmm7, %xmm9                   # w3*l3
    addsd   %xmm9, %xmm8                   # xmm8 = weighted sum numerator

    movsd   24(%rsp), %xmm11                # sumL
    divsd   %xmm11, %xmm8                   # xmm8 = left face raw
    movsd   %xmm8, 24(%rsp)

    # ================= blend + monotonicity clip =================
    movsd   16(%rsp), %xmm5                 # right raw
    movsd   24(%rsp), %xmm6                 # left raw
    movsd   32(%rsp), %xmm2                 # s2 (reload durable copy)

    movsd   (%rsp), %xmm9                   # flat[i]
    movsd   8(%rsp), %xmm10                 # 1-flat[i]

    movsd   %xmm5, %xmm7
    mulsd   %xmm9, %xmm7
    movsd   %xmm2, %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm7                   # xmm7 = blended right

    movsd   %xmm6, %xmm8
    mulsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm8                   # xmm8 = blended left

    # cond = (right - s2) * (s2 - left)
    movsd   %xmm7, %xmm5
    subsd   %xmm2, %xmm5                    # right - s2
    movsd   %xmm2, %xmm6
    subsd   %xmm8, %xmm6                    # s2 - left
    mulsd   %xmm6, %xmm5                    # cond

    xorpd   %xmm11, %xmm11                  # 0.0
    # mask = (cond > 0) ? all-ones : 0
    # cmpltsd a, b computes b < a -> we want cond > 0, i.e. 0 < cond
    movsd   %xmm5, %xmm6                    # xmm6 = cond (copy, will become mask)
    cmpltsd %xmm11, %xmm6                    # xmm6 = (xmm6(cond) < 0.0)? ... need correct direction

    # Recompute properly: mask = cond > 0
    # Using CMPSD with predicate: dst = (dst OP src) ; we want dst = cond, src = 0, op = GT (predicate 6 not available pre-AVX for cmpsd? use cmpnlesd)
    movsd   %xmm5, %xmm6
    xorpd   %xmm11, %xmm11
    cmpnlesd %xmm11, %xmm6                   # xmm6 = (0.0 < cond) ? -1 : 0 == cond>0

    # select: result = mask ? original : s2
    movapd  %xmm7, %xmm9                    # right candidate
    andpd   %xmm6, %xmm9                    # keep right where mask set
    movapd  %xmm6, %xmm11
    andnpd  %xmm2, %xmm11                   # s2 where mask clear
    orpd    %xmm11, %xmm9                   # xmm9 = final right

    movapd  %xmm8, %xmm10
    andpd   %xmm6, %xmm10                   # keep left where mask set
    movapd  %xmm6, %xmm11
    andnpd  %xmm2, %xmm11                   # s2 where mask clear
    orpd    %xmm11, %xmm10                  # xmm10 = final left

    # store results into qm (left face) and qp (right face) for this variable
    movsd   %xmm10, (%r15,%rcx,8)           # qm[i*7+v] = left
    movsd   %xmm9, (%r14,%rcx,8)            # qp[i*7+v] = right

    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lvar_loop

    # ---- floor density (var0) and pressure (var4) on both faces ----
    movsd   (%r15), %xmm0            # qm density
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r15)

    movsd   (%r14), %xmm0            # qp density
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r14)

    movsd   32(%r15), %xmm0          # qm pressure (var4 -> offset 4*8=32)
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r15)

    movsd   32(%r14), %xmm0          # qp pressure
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r14)

    incq    %r12
    cmpq    %r13, %r12
    jl      .Lcell_loop

.Lfn_done:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 16
.Lone:        .double 1.0
.Leps:        .double 1e-36
.Lc13_12:     .double 1.0833333333333333   # 13/12
.Lc1_4:       .double 0.25
.Lc1_6:       .double 0.16666666666666666  # 1/6
.Lc0_1:       .double 0.1
.Lc0_3:       .double 0.3
.Lc0_6:       .double 0.6
.Lc2:         .double 2.0
.Lc3:         .double 3.0
.Lc4:         .double 4.0
.Lc5:         .double 5.0
.Lc7:         .double 7.0
.Lc11:        .double 11.0
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 16
.Lsign_mask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
