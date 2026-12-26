# GNU as, AT&T syntax, x86-64 SysV
    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# Stack frame layout (relative to rsp, frame size = 464 bytes):
#   0 .. 55   : prevp[7]
#  56 .. 111  : qm[7]
# 112 .. 167  : qp[7]
# 168 .. 175  : hybrid flag
# 176 .. 183  : flattening m
# 184 .. 223  : UL[5]
# 224 .. 263  : UR[5]
# 264 .. 303  : FL[5]
# 304 .. 343  : FR[5]
# 344 .. 383  : US[5]
# 384 .. 463  : scratch (8 slots of 8 bytes) + up/um
#
# Registers:
#   rbp = n, r12 = q, r14 = shock, r15 = current flux face pointer
#   r13 = qc (pointer to Q(c,0)), rbx = c
#   xmm12 = cvisc, xmm13 = tiny, xmm14 = smalldens, xmm15 = smallpres

spark_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $464, %rsp

    movq    %rdi, %rbp
    movq    %rsi, %r12
    movq    %rdx, %r14
    movq    %rcx, 168(%rsp)
    movq    %r8,  %r15

    movapd  %xmm0, %xmm13
    movapd  %xmm1, %xmm14
    movapd  %xmm2, %xmm15
    movapd  %xmm3, %xmm12

    leaq    168(%r12), %r13
    movq    $-1, %rbx

.Lloop_start:
    cmp     %rbp, %rbx
    jg      .Lloop_end

    # ---------------- flattening ----------------
    movsd   c_one(%rip), %xmm0
    movsd   %xmm0, 176(%rsp)

    # D = -1
    movsd   32(%r13), %xmm0
    subsd   -80(%r13), %xmm0
    movsd   88(%r13), %xmm2
    subsd   -136(%r13), %xmm2
    movapd  %xmm0, %xmm3
    andpd   abs_mask(%rip), %xmm3
    movapd  %xmm2, %xmm4
    andpd   abs_mask(%rip), %xmm4
    movapd  %xmm4, %xmm5
    maxsd   c_1em99(%rip), %xmm5
    movapd  %xmm3, %xmm6
    divsd   %xmm5, %xmm6
    movsd   -16(%r13), %xmm7
    mulsd   -24(%r13), %xmm7
    movapd  %xmm3, %xmm8
    divsd   %xmm7, %xmm8
    movsd   c_0_85(%rip), %xmm9
    subsd   c_0_75(%rip), %xmm9
    movsd   c_0_85(%rip), %xmm10
    subsd   %xmm6, %xmm10
    divsd   %xmm9, %xmm10
    minsd   c_one(%rip), %xmm10
    pxor    %xmm0, %xmm0
    maxsd   %xmm0, %xmm10
    movsd   8(%r13), %xmm0
    comisd  -104(%r13), %xmm0
    jb      .Lfm1_true
    movsd   c_one(%rip), %xmm10
    jmp     .Lfm1_done
.Lfm1_true:
    movsd   c_0_75(%rip), %xmm1
    subsd   %xmm8, %xmm1
    divsd   c_0_5(%rip), %xmm1
    minsd   c_one(%rip), %xmm1
    maxsd   %xmm1, %xmm10
.Lfm1_done:
    movsd   176(%rsp), %xmm0
    minsd   %xmm10, %xmm0
    movsd   %xmm0, 176(%rsp)

    # D = 0
    movsd   88(%r13), %xmm0
    subsd   -24(%r13), %xmm0
    movsd   144(%r13), %xmm2
    subsd   -80(%r13), %xmm2
    movapd  %xmm0, %xmm3
    andpd   abs_mask(%rip), %xmm3
    movapd  %xmm2, %xmm4
    andpd   abs_mask(%rip), %xmm4
    movapd  %xmm4, %xmm5
    maxsd   c_1em99(%rip), %xmm5
    movapd  %xmm3, %xmm6
    divsd   %xmm5, %xmm6
    movsd   40(%r13), %xmm7
    mulsd   32(%r13), %xmm7
    movapd  %xmm3, %xmm8
    divsd   %xmm7, %xmm8
    movsd   c_0_85(%rip), %xmm9
    subsd   c_0_75(%rip), %xmm9
    movsd   c_0_85(%rip), %xmm10
    subsd   %xmm6, %xmm10
    divsd   %xmm9, %xmm10
    minsd   c_one(%rip), %xmm10
    pxor    %xmm0, %xmm0
    maxsd   %xmm0, %xmm10
    movsd   64(%r13), %xmm0
    comisd  -48(%r13), %xmm0
    jb      .Lf0_true
    movsd   c_one(%rip), %xmm10
    jmp     .Lf0_done
.Lf0_true:
    movsd   c_0_75(%rip), %xmm1
    subsd   %xmm8, %xmm1
    divsd   c_0_5(%rip), %xmm1
    minsd   c_one(%rip), %xmm1
    maxsd   %xmm1, %xmm10
.Lf0_done:
    movsd   176(%rsp), %xmm0
    minsd   %xmm10, %xmm0
    movsd   %xmm0, 176(%rsp)

    # D = 1
    movsd   144(%r13), %xmm0
    subsd   32(%r13), %xmm0
    movsd   200(%r13), %xmm2
    subsd   -24(%r13), %xmm2
    movapd  %xmm0, %xmm3
    andpd   abs_mask(%rip), %xmm3
    movapd  %xmm2, %xmm4
    andpd   abs_mask(%rip), %xmm4
    movapd  %xmm4, %xmm5
    maxsd   c_1em99(%rip), %xmm5
    movapd  %xmm3, %xmm6
    divsd   %xmm5, %xmm6
    movsd   96(%r13), %xmm7
    mulsd   88(%r13), %xmm7
    movapd  %xmm3, %xmm8
    divsd   %xmm7, %xmm8
    movsd   c_0_85(%rip), %xmm9
    subsd   c_0_75(%rip), %xmm9
    movsd   c_0_85(%rip), %xmm10
    subsd   %xmm6, %xmm10
    divsd   %xmm9, %xmm10
    minsd   c_one(%rip), %xmm10
    pxor    %xmm0, %xmm0
    maxsd   %xmm0, %xmm10
    movsd   120(%r13), %xmm0
    comisd  8(%r13), %xmm0
    jb      .Lf1_true
    movsd   c_one(%rip), %xmm10
    jmp     .Lf1_done
.Lf1_true:
    movsd   c_0_75(%rip), %xmm1
    subsd   %xmm8, %xmm1
    divsd   c_0_5(%rip), %xmm1
    minsd   c_one(%rip), %xmm1
    maxsd   %xmm1, %xmm10
.Lf1_done:
    movsd   176(%rsp), %xmm0
    minsd   %xmm10, %xmm0
    movsd   %xmm0, 176(%rsp)

    movsd   176(%rsp), %xmm11

    # ---------------- reconstruct (v = 0..6) ----------------
    xorl    %r10d, %r10d
.Lv_loop:
    movsd   -112(%r13,%r10,8), %xmm0
    movsd   %xmm0, 384(%rsp)
    movsd   -56(%r13,%r10,8), %xmm1
    movsd   %xmm1, 392(%rsp)
    movsd   0(%r13,%r10,8), %xmm2
    movsd   %xmm2, 400(%rsp)
    movsd   56(%r13,%r10,8), %xmm3
    movsd   %xmm3, 408(%rsp)
    movsd   112(%r13,%r10,8), %xmm4
    movsd   %xmm4, 416(%rsp)

    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   c_four(%rip), %xmm7
    movapd  %xmm2, %xmm8
    mulsd   c_three(%rip), %xmm8
    movapd  %xmm0, %xmm9
    subsd   %xmm7, %xmm9
    addsd   %xmm8, %xmm9
    mulsd   %xmm6, %xmm6
    mulsd   c_13_12(%rip), %xmm6
    mulsd   %xmm9, %xmm9
    mulsd   c_0_25(%rip), %xmm9
    addsd   %xmm9, %xmm6
    movsd   %xmm6, 424(%rsp)

    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    movapd  %xmm1, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   %xmm6, %xmm6
    mulsd   c_13_12(%rip), %xmm6
    mulsd   %xmm9, %xmm9
    mulsd   c_0_25(%rip), %xmm9
    addsd   %xmm9, %xmm6
    movsd   %xmm6, 432(%rsp)

    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   c_three(%rip), %xmm7
    movapd  %xmm3, %xmm8
    mulsd   c_four(%rip), %xmm8
    movapd  %xmm7, %xmm9
    subsd   %xmm8, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm6, %xmm6
    mulsd   c_13_12(%rip), %xmm6
    mulsd   %xmm9, %xmm9
    mulsd   c_0_25(%rip), %xmm9
    addsd   %xmm9, %xmm6
    movsd   %xmm6, 440(%rsp)

    movsd   424(%rsp), %xmm0
    subsd   %xmm6, %xmm0
    andpd   abs_mask(%rip), %xmm0

    movsd   424(%rsp), %xmm1
    addsd   c_1em36(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   c_one(%rip), %xmm2
    movsd   %xmm2, 424(%rsp)

    movsd   432(%rsp), %xmm1
    addsd   c_1em36(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   c_one(%rip), %xmm2
    movsd   %xmm2, 432(%rsp)

    movsd   440(%rsp), %xmm1
    addsd   c_1em36(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    addsd   c_one(%rip), %xmm2
    movsd   %xmm2, 440(%rsp)

    movsd   384(%rsp), %xmm0
    movsd   392(%rsp), %xmm1
    movsd   400(%rsp), %xmm2
    movsd   408(%rsp), %xmm3
    movsd   416(%rsp), %xmm4

    movsd   424(%rsp), %xmm5
    mulsd   c_0_1(%rip), %xmm5
    movsd   432(%rsp), %xmm6
    mulsd   c_0_6(%rip), %xmm6
    movsd   440(%rsp), %xmm7
    mulsd   c_0_3(%rip), %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   c_one(%rip), %xmm9
    divsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm5
    mulsd   %xmm9, %xmm6
    mulsd   %xmm9, %xmm7

    movapd  %xmm0, %xmm8
    mulsd   c_2_6(%rip), %xmm8
    movapd  %xmm1, %xmm10
    mulsd   c_neg7_6(%rip), %xmm10
    addsd   %xmm10, %xmm8
    movapd  %xmm2, %xmm10
    mulsd   c_11_6(%rip), %xmm10
    addsd   %xmm10, %xmm8
    mulsd   %xmm5, %xmm8

    movapd  %xmm1, %xmm10
    mulsd   c_neg1_6(%rip), %xmm10
    movapd  %xmm2, %xmm9
    mulsd   c_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    movapd  %xmm3, %xmm9
    mulsd   c_2_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm8

    movapd  %xmm2, %xmm10
    mulsd   c_2_6(%rip), %xmm10
    movapd  %xmm3, %xmm9
    mulsd   c_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    movapd  %xmm4, %xmm9
    mulsd   c_neg1_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm8

    movapd  %xmm11, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   c_one(%rip), %xmm10
    subsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 448(%rsp)

    movsd   424(%rsp), %xmm5
    mulsd   c_0_3(%rip), %xmm5
    movsd   432(%rsp), %xmm6
    mulsd   c_0_6(%rip), %xmm6
    movsd   440(%rsp), %xmm7
    mulsd   c_0_1(%rip), %xmm7
    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   c_one(%rip), %xmm9
    divsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm5
    mulsd   %xmm9, %xmm6
    mulsd   %xmm9, %xmm7

    movapd  %xmm0, %xmm8
    mulsd   c_neg1_6(%rip), %xmm8
    movapd  %xmm1, %xmm10
    mulsd   c_5_6(%rip), %xmm10
    addsd   %xmm10, %xmm8
    movapd  %xmm2, %xmm10
    mulsd   c_2_6(%rip), %xmm10
    addsd   %xmm10, %xmm8
    mulsd   %xmm5, %xmm8

    movapd  %xmm1, %xmm10
    mulsd   c_2_6(%rip), %xmm10
    movapd  %xmm2, %xmm9
    mulsd   c_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    movapd  %xmm3, %xmm9
    mulsd   c_neg1_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm8

    movapd  %xmm2, %xmm10
    mulsd   c_11_6(%rip), %xmm10
    movapd  %xmm3, %xmm9
    mulsd   c_neg7_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    movapd  %xmm4, %xmm9
    mulsd   c_2_6(%rip), %xmm9
    addsd   %xmm9, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm8

    movapd  %xmm11, %xmm9
    mulsd   %xmm8, %xmm9
    movsd   c_one(%rip), %xmm10
    subsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm9, 456(%rsp)

    movsd   448(%rsp), %xmm0
    movsd   456(%rsp), %xmm1
    movsd   400(%rsp), %xmm2
    movapd  %xmm0, %xmm3
    subsd   %xmm2, %xmm3
    movapd  %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm4, %xmm3
    pxor    %xmm4, %xmm4
    comisd  %xmm4, %xmm3
    ja      .Lmono_keep
    movapd  %xmm2, %xmm0
    movapd  %xmm2, %xmm1
.Lmono_keep:
    movsd   %xmm0, 112(%rsp,%r10,8)
    movsd   %xmm1, 56(%rsp,%r10,8)

    incq    %r10
    cmpq    $7, %r10
    jl      .Lv_loop

    movsd   112(%rsp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 112(%rsp)
    movsd   144(%rsp), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 144(%rsp)
    movsd   56(%rsp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   88(%rsp), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 88(%rsp)

    cmpq    $0, %rbx
    jl      .Lskip_riemann

    # hll flag
    movq    168(%rsp), %rax
    xorl    %r9d, %r9d
    testq   %rax, %rax
    jz      .Lhll_flag_done
    movq    (%r14,%rbx,8), %r11
    movq    8(%r14,%rbx,8), %rax
    orq     %rax, %r11
    testq   %r11, %r11
    jz      .Lhll_flag_done
    movl    $1, %r9d
.Lhll_flag_done:

    pxor    %xmm1, %xmm1
    movsd   0(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jae     .Lchk1
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux
.Lchk1:
    movsd   56(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jae     .Lchk2
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux
.Lchk2:
    movsd   32(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jae     .Lchk3
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux
.Lchk3:
    movsd   88(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    jae     .Lchk4
    comisd  %xmm1, %xmm0
    ja      .Lzero_flux
.Lchk4:
    jmp     .Lriemann_normal

.Lzero_flux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    jmp     .Lriemann_done

.Lriemann_normal:
    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    divsd   0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   96(%rsp), %xmm1
    mulsd   88(%rsp), %xmm1
    divsd   56(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1

    movsd   8(%rsp), %xmm2
    subsd   %xmm0, %xmm2
    movsd   64(%rsp), %xmm3
    subsd   %xmm1, %xmm3
    movapd  %xmm2, %xmm4
    minsd   %xmm3, %xmm4

    movsd   8(%rsp), %xmm5
    addsd   %xmm0, %xmm5
    movsd   64(%rsp), %xmm6
    addsd   %xmm1, %xmm6
    movapd  %xmm5, %xmm7
    maxsd   %xmm6, %xmm7

    movsd   %xmm4, 384(%rsp)
    movsd   %xmm7, 392(%rsp)

    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   24(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   0(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   c_0_5(%rip), %xmm2
    addsd   48(%rsp), %xmm2
    movsd   %xmm2, 216(%rsp)

    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 192(%rsp)
    movsd   16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 200(%rsp)
    movsd   24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 208(%rsp)

    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   72(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   80(%rsp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   56(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   c_0_5(%rip), %xmm2
    addsd   104(%rsp), %xmm2
    movsd   %xmm2, 256(%rsp)

    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 232(%rsp)
    movsd   72(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 240(%rsp)
    movsd   80(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 248(%rsp)

    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 272(%rsp)
    movsd   16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 280(%rsp)
    movsd   24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 288(%rsp)
    movsd   216(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    movsd   %xmm1, 296(%rsp)

    movsd   232(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   88(%rsp), %xmm1
    movsd   %xmm1, 312(%rsp)
    movsd   72(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 320(%rsp)
    movsd   80(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 328(%rsp)
    movsd   256(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    movsd   %xmm1, 336(%rsp)

    testl   %r9d, %r9d
    jz      .Lnot_hll

    pxor    %xmm1, %xmm1
    movsd   384(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    ja      .LhllFL
    movsd   392(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .LhllFR

    movsd   384(%rsp), %xmm8
    movsd   392(%rsp), %xmm9
    movapd  %xmm9, %xmm10
    subsd   %xmm8, %xmm10
    movapd  %xmm9, %xmm11
    mulsd   %xmm8, %xmm11

    movsd   264(%rsp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   304(%rsp), %xmm2
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm0
    movsd   224(%rsp), %xmm3
    subsd   184(%rsp), %xmm3
    mulsd   %xmm11, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 0(%r15)

    movsd   272(%rsp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   312(%rsp), %xmm2
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm0
    movsd   232(%rsp), %xmm3
    subsd   192(%rsp), %xmm3
    mulsd   %xmm11, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 8(%r15)

    movsd   280(%rsp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   320(%rsp), %xmm2
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm0
    movsd   240(%rsp), %xmm3
    subsd   200(%rsp), %xmm3
    mulsd   %xmm11, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 16(%r15)

    movsd   288(%rsp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   328(%rsp), %xmm2
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm0
    movsd   248(%rsp), %xmm3
    subsd   208(%rsp), %xmm3
    mulsd   %xmm11, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 24(%r15)

    movsd   296(%rsp), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   336(%rsp), %xmm2
    mulsd   %xmm8, %xmm2
    subsd   %xmm2, %xmm0
    movsd   256(%rsp), %xmm3
    subsd   216(%rsp), %xmm3
    mulsd   %xmm11, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm10, %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lriemann_done

.LhllFL:
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lriemann_done

.LhllFR:
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lriemann_done

.Lnot_hll:
    pxor    %xmm1, %xmm1
    movsd   384(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .LnotHllFL

    movsd   392(%rsp), %xmm0
    subsd   64(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1

    movsd   384(%rsp), %xmm2
    subsd   8(%rsp), %xmm2
    movsd   0(%rsp), %xmm3
    mulsd   8(%rsp), %xmm3
    mulsd   %xmm2, %xmm3

    subsd   %xmm3, %xmm1
    addsd   32(%rsp), %xmm1
    subsd   88(%rsp), %xmm1

    movsd   56(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   0(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm1
    movsd   %xmm1, 400(%rsp)

    movsd   384(%rsp), %xmm2
    subsd   8(%rsp), %xmm2
    movsd   %xmm2, 408(%rsp)

    movsd   384(%rsp), %xmm3
    subsd   %xmm1, %xmm3
    movsd   %xmm3, 416(%rsp)

    movsd   392(%rsp), %xmm4
    subsd   64(%rsp), %xmm4
    movsd   %xmm4, 424(%rsp)

    movsd   392(%rsp), %xmm5
    subsd   %xmm1, %xmm5
    movsd   %xmm5, 432(%rsp)

    movapd  %xmm1, %xmm6
    subsd   8(%rsp), %xmm6
    mulsd   408(%rsp), %xmm6
    mulsd   0(%rsp), %xmm6
    addsd   32(%rsp), %xmm6
    movsd   %xmm6, 440(%rsp)

    pxor    %xmm0, %xmm0
    movsd   400(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Lqs_negative

    movsd   408(%rsp), %xmm2
    movsd   416(%rsp), %xmm3
    movsd   400(%rsp), %xmm1
    movsd   184(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 344(%rsp)
    movapd  %xmm0, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 352(%rsp)
    movsd   200(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 360(%rsp)
    movsd   208(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 368(%rsp)
    movsd   216(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   440(%rsp), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   32(%rsp), %xmm10
    mulsd   8(%rsp), %xmm10
    subsd   %xmm10, %xmm9
    divsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 376(%rsp)

    movsd   384(%rsp), %xmm4
    movsd   344(%rsp), %xmm0
    subsd   184(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   264(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   352(%rsp), %xmm0
    subsd   192(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   272(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   360(%rsp), %xmm0
    subsd   200(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   280(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   368(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   288(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   376(%rsp), %xmm0
    subsd   216(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   296(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lriemann_done

.Lqs_negative:
    pxor    %xmm0, %xmm0
    movsd   392(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Lriemann_SRneg

    movsd   424(%rsp), %xmm2
    movsd   432(%rsp), %xmm3
    movsd   400(%rsp), %xmm1
    movsd   224(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 344(%rsp)
    movapd  %xmm0, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 352(%rsp)
    movsd   240(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 360(%rsp)
    movsd   248(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 368(%rsp)
    movsd   256(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    divsd   %xmm3, %xmm0
    movsd   440(%rsp), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   88(%rsp), %xmm10
    mulsd   64(%rsp), %xmm10
    subsd   %xmm10, %xmm9
    divsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm0
    movsd   %xmm0, 376(%rsp)

    movsd   392(%rsp), %xmm4
    movsd   344(%rsp), %xmm0
    subsd   224(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   304(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   352(%rsp), %xmm0
    subsd   232(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   312(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   360(%rsp), %xmm0
    subsd   240(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   320(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   368(%rsp), %xmm0
    subsd   248(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   328(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   376(%rsp), %xmm0
    subsd   256(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   336(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lriemann_done

.Lriemann_SRneg:
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)
    jmp     .Lriemann_done

.LnotHllFL:
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 8(%r15)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 16(%r15)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 24(%r15)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 32(%r15)

.Lriemann_done:
    # ---------------- artificial viscosity ----------------
    movsd   8(%r13), %xmm0
    movsd   -48(%r13), %xmm1
    subsd   %xmm0, %xmm1
    pxor    %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    mulsd   %xmm12, %xmm1
    movsd   %xmm1, 384(%rsp)

    movsd   -48(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -40(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   -32(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   c_0_5(%rip), %xmm0
    mulsd   -56(%r13), %xmm0
    addsd   -8(%r13), %xmm0
    movsd   %xmm0, 392(%rsp)

    movsd   8(%r13), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   24(%r13), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   c_0_5(%rip), %xmm0
    mulsd   0(%r13), %xmm0
    addsd   48(%r13), %xmm0
    movsd   %xmm0, 400(%rsp)

    movsd   -56(%r13), %xmm0
    subsd   0(%r13), %xmm0
    mulsd   384(%rsp), %xmm0
    addsd   0(%r15), %xmm0
    movsd   %xmm0, 0(%r15)

    movsd   -56(%r13), %xmm0
    mulsd   -48(%r13), %xmm0
    movsd   0(%r13), %xmm2
    mulsd   8(%r13), %xmm2
    subsd   %xmm2, %xmm0
    mulsd   384(%rsp), %xmm0
    addsd   8(%r15), %xmm0
    movsd   %xmm0, 8(%r15)

    movsd   -56(%r13), %xmm0
    mulsd   -40(%r13), %xmm0
    movsd   0(%r13), %xmm2
    mulsd   16(%r13), %xmm2
    subsd   %xmm2, %xmm0
    mulsd   384(%rsp), %xmm0
    addsd   16(%r15), %xmm0
    movsd   %xmm0, 16(%r15)

    movsd   -56(%r13), %xmm0
    mulsd   -32(%r13), %xmm0
    movsd   0(%r13), %xmm2
    mulsd   24(%r13), %xmm2
    subsd   %xmm2, %xmm0
    mulsd   384(%rsp), %xmm0
    addsd   24(%r15), %xmm0
    movsd   %xmm0, 24(%r15)

    movsd   392(%rsp), %xmm0
    subsd   400(%rsp), %xmm0
    mulsd   384(%rsp), %xmm0
    addsd   32(%r15), %xmm0
    movsd   %xmm0, 32(%r15)

    addq    $40, %r15

.Lskip_riemann:
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 0(%rsp)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 32(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 40(%rsp)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 48(%rsp)

    addq    $56, %r13
    incq    %rbx
    jmp     .Lloop_start

.Lloop_end:
    addq    $464, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size spark_faceflux, . - spark_faceflux

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x0000000000000000

    .align 8
c_one:     .double 1.0
c_0_85:    .double 0.85
c_0_75:    .double 0.75
c_0_25:    .double 0.25
c_0_5:     .double 0.5
c_1em99:   .double 1e-99
c_1em36:   .double 1e-36
c_13_12:   .double 1.0833333333333333333
c_four:    .double 4.0
c_three:   .double 3.0
c_0_1:     .double 0.1
c_0_6:     .double 0.6
c_0_3:     .double 0.3
c_2_6:     .double 0.3333333333333333333
c_neg7_6:  .double -1.1666666666666666667
c_11_6:    .double 1.8333333333333333333
c_neg1_6:  .double -0.1666666666666666667
c_5_6:     .double 0.8333333333333333333
