# spark_weno: fifth-order WENO-Z reconstruction (scalar SSE2 implementation)
# void spark_weno(long n, const double *q, const double *flat, double smalldens,
#                  double smallpres, double *qm, double *qp)
#
# SysV AMD64 ABI arguments:
#   rdi = n
#   rsi = q
#   rdx = flat
#   xmm0 = smalldens
#   xmm1 = smallpres
#   rcx = qm
#   r8  = qp

    .text
    .globl spark_weno
    .type spark_weno,@function

# Stack frame (after sub):
#   0(%rsp)  : smalldens (double)
#   8(%rsp)  : smallpres (double)
#  16(%rsp)  : i (loop counter, long)
#  24(%rsp)  : n (long)
#  32(%rsp)  : q ptr
#  40(%rsp)  : flat ptr
#  48(%rsp)  : qm ptr
#  56(%rsp)  : qp ptr
#  64(%rsp)  : s2 cell ptr (q + 56*(i+2))
#  72(%rsp)  : flat[i] (double)
#  80(%rsp)  : qm cell ptr for this i
#  88(%rsp)  : qp cell ptr for this i
#  96(%rsp)  : v (variable index 0..6)
# 104(%rsp)  : qmface (double scratch)
# 112(%rsp)  : qpface (double scratch)
#  -- total 120 bytes, round up to 128 for alignment safety

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $136, %rsp

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movq    $0, 16(%rsp)
    movq    %rdi, 24(%rsp)
    movq    %rsi, 32(%rsp)
    movq    %rdx, 40(%rsp)
    movq    %rcx, 48(%rsp)
    movq    %r8, 56(%rsp)

    movq    24(%rsp), %rax
    cmpq    $1, %rax
    jl      .Lret

.Lcell_loop:
    movq    16(%rsp), %rax
    movq    24(%rsp), %rbx
    cmpq    %rbx, %rax
    jge     .Lret

    # s2 cell pointer = q + 56*(i+2)
    movq    32(%rsp), %rbx
    leaq    2(%rax), %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rbx
    movq    %rbx, 64(%rsp)

    # flat[i]
    movq    40(%rsp), %rbx
    movsd   (%rbx,%rax,8), %xmm0
    movsd   %xmm0, 72(%rsp)

    # qm cell ptr = qm + 56*i
    movq    48(%rsp), %rbx
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rcx, %rbx
    movq    %rbx, 80(%rsp)

    # qp cell ptr = qp + 56*i
    movq    56(%rsp), %rbx
    addq    %rcx, %rbx
    movq    %rbx, 88(%rsp)

    movq    $0, 96(%rsp)

.Lvar_loop:
    movq    96(%rsp), %rax
    cmpq    $7, %rax
    jge     .Lvar_done

    # Load s0..s4 for this variable: s_k = *(s2cellptr + 56*(k-2) + 8*v)
    movq    64(%rsp), %rbx
    movq    96(%rsp), %rcx
    leaq    (%rbx,%rcx,8), %rbx        # rbx = &s2cell[v]  (this is s2 value address)

    movsd   -112(%rbx), %xmm0          # s0
    movsd   -56(%rbx), %xmm1           # s1
    movsd   0(%rbx), %xmm2             # s2
    movsd   56(%rbx), %xmm3            # s3
    movsd   112(%rbx), %xmm4           # s4

    # b1 = 13/12*(s0 - 2 s1 + s2)^2 + 1/4*(s0 - 4 s1 + 3 s2)^2
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5               # s0 - 2 s1 + s2
    mulsd   %xmm5, %xmm5               # ^2
    mulsd   .Lc13_12(%rip), %xmm5

    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6                # s0 - 4 s1
    movsd   %xmm2, %xmm7
    mulsd   .Lc3(%rip), %xmm7
    addsd   %xmm7, %xmm6                # s0 - 4 s1 + 3 s2
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1_4(%rip), %xmm6

    addsd   %xmm6, %xmm5               # b1 in xmm5
    movsd   %xmm5, %xmm8                # xmm8 = b1

    # b2 = 13/12*(s1 - 2 s2 + s3)^2 + 1/4*(s1 - s3)^2
    movsd   %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5                # s1 - 2 s2 + s3
    mulsd   %xmm5, %xmm5
    mulsd   .Lc13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6                # s1 - s3
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1_4(%rip), %xmm6

    addsd   %xmm6, %xmm5               # b2
    movsd   %xmm5, %xmm9                # xmm9 = b2

    # b3 = 13/12*(s2 - 2 s3 + s4)^2 + 1/4*(3 s2 - 4 s3 + s4)^2
    movsd   %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5                # s2 - 2 s3 + s4
    mulsd   %xmm5, %xmm5
    mulsd   .Lc13_12(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6                # 3 s2 - 4 s3
    addsd   %xmm4, %xmm6                # 3 s2 - 4 s3 + s4
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1_4(%rip), %xmm6

    addsd   %xmm6, %xmm5               # b3
    movsd   %xmm5, %xmm13               # xmm13 = b3

    # tau = |b1 - b3|
    movsd   %xmm8, %xmm14
    subsd   %xmm13, %xmm14
    andpd   .Labsmask(%rip), %xmm14     # xmm14 = tau

    # c1 = 1 + tau/(b1+eps); c2 = 1 + tau/(b2+eps); c3 = 1 + tau/(b3+eps)
    movsd   %xmm8, %xmm0
    addsd   .Leps(%rip), %xmm0
    movsd   %xmm14, %xmm15
    divsd   %xmm0, %xmm15
    addsd   .Lone(%rip), %xmm15          # xmm15 = c1

    movsd   %xmm9, %xmm0
    addsd   .Leps(%rip), %xmm0
    movsd   %xmm14, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1           # xmm1 = c2

    movsd   %xmm13, %xmm0
    addsd   .Leps(%rip), %xmm0
    movsd   %xmm14, %xmm6
    divsd   %xmm0, %xmm6
    addsd   .Lone(%rip), %xmm6           # xmm6 = c3

    # Save c1,c2,c3 to stack temporarily (we need xmm regs for s-values again)
    sub     $48, %rsp
    movsd   %xmm15, 0(%rsp)      # c1
    movsd   %xmm1, 8(%rsp)       # c2
    movsd   %xmm6, 16(%rsp)      # c3
    movsd   %xmm0, 24(%rsp)      # scratch unused but reserved
    movsd   %xmm2, 32(%rsp)      # s2 saved
    # re-fetch s0,s1,s3,s4 (still in xmm0,1,3,4? xmm0 got overwritten; reload from memory)
    movsd   -112(%rbx), %xmm0    # s0
    movsd   -56(%rbx), %xmm1     # s1
    movsd   56(%rbx), %xmm3      # s3
    movsd   112(%rbx), %xmm4     # s4
    movsd   32(%rsp), %xmm2      # s2

    # Right-face candidates:
    # r1 = (2 s0 - 7 s1 + 11 s2)/6
    movsd   %xmm0, %xmm5
    mulsd   .Lc2d(%rip), %xmm5
    movsd   %xmm1, %xmm7
    mulsd   .Lc7(%rip), %xmm7
    subsd   %xmm7, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   .Lc11(%rip), %xmm7
    addsd   %xmm7, %xmm5
    mulsd   .Lc1_6(%rip), %xmm5          # xmm5 = r1

    # r2 = (-s1 + 5 s2 + 2 s3)/6
    movsd   %xmm1, %xmm7
    xorpd   .Lsignmask(%rip), %xmm7      # -s1
    movsd   %xmm2, %xmm9
    mulsd   .Lc5(%rip), %xmm9
    addsd   %xmm9, %xmm7
    movsd   %xmm3, %xmm9
    mulsd   .Lc2d(%rip), %xmm9
    addsd   %xmm9, %xmm7
    mulsd   .Lc1_6(%rip), %xmm7          # xmm7 = r2

    # r3 = (2 s2 + 5 s3 - s4)/6
    movsd   %xmm2, %xmm9
    mulsd   .Lc2d(%rip), %xmm9
    movsd   %xmm3, %xmm10b
    # (note: xmm10 holds flat[i] loaded later; use xmm11 instead for temp)
    movsd   %xmm3, %xmm11
    mulsd   .Lc5(%rip), %xmm11
    addsd   %xmm11, %xmm9
    subsd   %xmm4, %xmm9
    mulsd   .Lc1_6(%rip), %xmm9          # xmm9 = r3

    # weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, normalize
    movsd   0(%rsp), %xmm12
    mulsd   .Lw01(%rip), %xmm12          # w1
    movsd   8(%rsp), %xmm13
    mulsd   .Lw06(%rip), %xmm13          # w2
    movsd   16(%rsp), %xmm14
    mulsd   .Lw03(%rip), %xmm14          # w3

    movsd   %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15               # sum

    mulsd   %xmm12, %xmm5                # w1*r1
    mulsd   %xmm13, %xmm7                # w2*r2
    mulsd   %xmm14, %xmm9                # w3*r3
    addsd   %xmm7, %xmm5
    addsd   %xmm9, %xmm5
    divsd   %xmm15, %xmm5                # xmm5 = right face value (unmixed)

    movsd   %xmm5, 24(%rsp)              # store right face raw

    # Left-face candidates:
    # l1 = (-s0 + 5 s1 + 2 s2)/6
    movsd   %xmm0, %xmm6
    xorpd   .Lsignmask(%rip), %xmm6
    movsd   %xmm1, %xmm11
    mulsd   .Lc5(%rip), %xmm11
    addsd   %xmm11, %xmm6
    movsd   %xmm2, %xmm11
    mulsd   .Lc2d(%rip), %xmm11
    addsd   %xmm11, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6          # xmm6 = l1

    # l2 = (2 s1 + 5 s2 - s3)/6
    movsd   %xmm1, %xmm11
    mulsd   .Lc2d(%rip), %xmm11
    movsd   %xmm2, %xmm15
    mulsd   .Lc5(%rip), %xmm15
    addsd   %xmm15, %xmm11
    subsd   %xmm3, %xmm11
    mulsd   .Lc1_6(%rip), %xmm11         # xmm11 = l2

    # l3 = (11 s2 - 7 s3 + 2 s4)/6
    movsd   %xmm2, %xmm15
    mulsd   .Lc11(%rip), %xmm15
    movsd   %xmm3, %xmm13
    mulsd   .Lc7(%rip), %xmm13
    subsd   %xmm13, %xmm15
    movsd   %xmm4, %xmm13
    mulsd   .Lc2d(%rip), %xmm13
    addsd   %xmm13, %xmm15
    mulsd   .Lc1_6(%rip), %xmm15         # xmm15 = l3

    # left weights: wl1=0.3*c1, wl2=0.6*c2, wl3=0.1*c3
    movsd   0(%rsp), %xmm12
    mulsd   .Lw03(%rip), %xmm12
    movsd   8(%rsp), %xmm13
    mulsd   .Lw06(%rip), %xmm13
    movsd   16(%rsp), %xmm14
    mulsd   .Lw01(%rip), %xmm14

    movsd   %xmm12, %xmm9
    addsd   %xmm13, %xmm9
    addsd   %xmm14, %xmm9                # sum left weights

    mulsd   %xmm12, %xmm6                # wl1*l1
    mulsd   %xmm13, %xmm11                # wl2*l2
    mulsd   %xmm14, %xmm15                # wl3*l3
    addsd   %xmm11, %xmm6
    addsd   %xmm15, %xmm6
    divsd   %xmm9, %xmm6                  # xmm6 = left face value (unmixed)

    # Now mix with cell value and apply monotonicity reset.
    movsd   32(%rsp), %xmm2               # s2
    movsd   24(%rsp), %xmm5               # right raw
    # flat[i]
    movsd   72(%rsp+48), %xmm10           # adjust offset: we pushed 48 bytes, orig 72(%rsp) now 120(%rsp)
    # fix: recompute correct offset below instead
    movsd   120(%rsp), %xmm10             # flat[i] (72+48)

    movsd   .Lone(%rip), %xmm1
    subsd   %xmm10, %xmm1                 # 1 - flat[i]

    # right = flat*rightraw + (1-flat)*s2
    movsd   %xmm5, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm2, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm7                  # mixed right in xmm7

    # left = flat*leftraw + (1-flat)*s2
    movsd   %xmm6, %xmm11
    mulsd   %xmm10, %xmm11
    movsd   %xmm2, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm11                 # mixed left in xmm11

    # monotonicity check: (right - s2)*(s2 - left) <= 0 -> both = s2
    movsd   %xmm7, %xmm13
    subsd   %xmm2, %xmm13                  # right - s2
    movsd   %xmm2, %xmm14
    subsd   %xmm11, %xmm14                 # s2 - left
    mulsd   %xmm14, %xmm13                 # product

    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm13
    jbe     .Lmono_reset
    jmp     .Lmono_done

.Lmono_reset:
    movsd   %xmm2, %xmm7
    movsd   %xmm2, %xmm11

.Lmono_done:
    # restore stack (we pushed 48 bytes)
    movsd   %xmm7, 24(%rsp)   # store mixed right temporarily (reuse slot)
    movsd   %xmm11, 32(%rsp)  # store mixed left temporarily (reuse slot, overwrite s2 copy, no longer needed)

    movsd   24(%rsp), %xmm7
    movsd   32(%rsp), %xmm11

    add     $48, %rsp

    # Write qm (left) and qp (right) for this variable
    movq    96(%rsp), %rax
    movq    80(%rsp), %rbx
    movsd   %xmm11, (%rbx,%rax,8)         # qm cell[v] = left
    movq    88(%rsp), %rbx
    movsd   %xmm7, (%rbx,%rax,8)          # qp cell[v] = right

    incq    96(%rsp)
    jmp     .Lvar_loop

.Lvar_done:
    # Apply floors: density (v=0) and pressure (v=4) for both qm and qp
    movq    80(%rsp), %rbx
    movsd   (%rbx), %xmm0
    movsd   0(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx)

    movsd   32(%rbx), %xmm0
    movsd   8(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rbx)

    movq    88(%rsp), %rbx
    movsd   (%rbx), %xmm0
    movsd   0(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx)

    movsd   32(%rbx), %xmm0
    movsd   8(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rbx)

    incq    16(%rsp)
    jmp     .Lcell_loop

.Lret:
    add     $136, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Lc13_12: .double 1.0833333333333333
.Lc1_4:   .double 0.25
.Lc3:     .double 3.0
.Lc4:     .double 4.0
.Lc2d:    .double 2.0
.Lc5:     .double 5.0
.Lc7:     .double 7.0
.Lc11:    .double 11.0
.Lc1_6:   .double 0.16666666666666666
.Lw01:    .double 0.1
.Lw03:    .double 0.3
.Lw06:    .double 0.6
.Lone:    .double 1.0
.Leps:    .double 1e-36
.align 16
.Labsmask: .quad 0x7fffffffffffffff
           .quad 0x7fffffffffffffff
.align 16
.Lsignmask: .quad 0x8000000000000000
            .quad 0x8000000000000000
