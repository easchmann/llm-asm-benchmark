# spark_weno.S
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)
#
# SysV AMD64 calling convention:
#   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
#   rcx = qm, r8 = qp

    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $96, %rsp
    # Scratch layout (offsets from rsp):
    #  0: smalldens
    #  8: smallpres
    # 16: qm_cell_ptr
    # 24: qp_cell_ptr
    # 32: f
    # 40: one_minus_f
    # 48: s0
    # 56: s1
    # 64: s2
    # 72: s3
    # 80: s4

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    mov     %rdi, %r12        # n
    mov     %rsi, %r13        # q
    mov     %rdx, %r14        # flat
    mov     %rcx, %r15        # qm
    mov     %r8,  %rbp        # qp

    test    %r12, %r12
    jle     .Lfunc_done

    xor     %rbx, %rbx        # i = 0

.Louter:
    cmp     %r12, %rbx
    jge     .Lfunc_done

    lea     2(%rbx), %rax
    imul    $56, %rax, %rax
    add     %r13, %rax
    mov     %rax, %r9          # r9 = s2 base ptr (cell i, var 0)

    movsd   (%r14,%rbx,8), %xmm0
    movsd   %xmm0, 32(%rsp)        # f
    movsd   .Lone(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, 40(%rsp)        # 1 - f

    imul    $56, %rbx, %rax
    lea     (%r15,%rax), %rcx
    mov     %rcx, 16(%rsp)         # qm cell ptr
    lea     (%rbp,%rax), %rcx
    mov     %rcx, 24(%rsp)         # qp cell ptr

    xor     %r8d, %r8d             # v = 0

.Linner_v:
    cmp     $7, %r8d
    jge     .Lclamp

    mov     %r8, %rax
    shl     $3, %rax               # v*8

    lea     -112(%r9,%rax), %r10
    lea     -56(%r9,%rax), %r11
    lea     0(%r9,%rax), %rdx
    lea     56(%r9,%rax), %rsi
    lea     112(%r9,%rax), %rdi

    movsd   (%r10), %xmm0
    movsd   %xmm0, 48(%rsp)
    movsd   (%r11), %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   (%rdx), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   (%rsi), %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   (%rdi), %xmm0
    movsd   %xmm0, 80(%rsp)

    movsd   48(%rsp), %xmm0
    movsd   56(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    movsd   72(%rsp), %xmm3
    movsd   80(%rsp), %xmm4

    # b1
    movapd  %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc1312(%rip), %xmm5

    movapd  %xmm1, %xmm6
    mulsd   .Lc4(%rip), %xmm6
    movapd  %xmm0, %xmm7
    subsd   %xmm6, %xmm7
    movapd  %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    addsd   %xmm6, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc14(%rip), %xmm7
    addsd   %xmm7, %xmm5            # xmm5 = b1

    # b2
    movapd  %xmm1, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm6

    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc14(%rip), %xmm7
    addsd   %xmm7, %xmm6            # xmm6 = b2

    # b3
    movapd  %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1312(%rip), %xmm7

    movapd  %xmm2, %xmm8
    mulsd   .Lc3(%rip), %xmm8
    movapd  %xmm3, %xmm9
    mulsd   .Lc4(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc14(%rip), %xmm8
    addsd   %xmm8, %xmm7            # xmm7 = b3

    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .Labsmask(%rip), %xmm8  # xmm8 = tau

    movapd  %xmm5, %xmm9
    addsd   .Leps(%rip), %xmm9
    movapd  %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lone(%rip), %xmm10     # xmm10 = c1

    movapd  %xmm6, %xmm9
    addsd   .Leps(%rip), %xmm9
    movapd  %xmm8, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .Lone(%rip), %xmm11     # xmm11 = c2

    movapd  %xmm7, %xmm9
    addsd   .Leps(%rip), %xmm9
    movapd  %xmm8, %xmm12
    divsd   %xmm9, %xmm12
    addsd   .Lone(%rip), %xmm12     # xmm12 = c3

    # ---- right face weights ----
    movapd  %xmm10, %xmm13
    mulsd   .Ld1r(%rip), %xmm13
    movapd  %xmm11, %xmm14
    mulsd   .Ld2r(%rip), %xmm14
    movapd  %xmm12, %xmm15
    mulsd   .Ld3r(%rip), %xmm15

    movapd  %xmm13, %xmm9
    addsd   %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    divsd   %xmm9, %xmm13
    divsd   %xmm9, %xmm14
    divsd   %xmm9, %xmm15

    # poly1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd   48(%rsp), %xmm0
    mulsd   .Lc2(%rip), %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   .Lc7(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   64(%rsp), %xmm1
    mulsd   .Lc11(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   .Lc16(%rip), %xmm0
    mulsd   %xmm13, %xmm0           # w1*poly1

    # poly2 = (-s1 + 5*s2 + 2*s3)/6
    movsd   64(%rsp), %xmm1
    mulsd   .Lc5(%rip), %xmm1
    movsd   56(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   72(%rsp), %xmm2
    mulsd   .Lc2(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   .Lc16(%rip), %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm0

    # poly3 = (2*s2 + 5*s3 - s4)/6
    movsd   64(%rsp), %xmm1
    mulsd   .Lc2(%rip), %xmm1
    movsd   72(%rsp), %xmm2
    mulsd   .Lc5(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   80(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   .Lc16(%rip), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm0             # xmm0 = r_raw

    # ---- left face weights ----
    movapd  %xmm10, %xmm13
    mulsd   .Ld1l(%rip), %xmm13
    movapd  %xmm11, %xmm14
    mulsd   .Ld2l(%rip), %xmm14
    movapd  %xmm12, %xmm15
    mulsd   .Ld3l(%rip), %xmm15

    movapd  %xmm13, %xmm9
    addsd   %xmm14, %xmm9
    addsd   %xmm15, %xmm9
    divsd   %xmm9, %xmm13
    divsd   %xmm9, %xmm14
    divsd   %xmm9, %xmm15

    # poly1l = (-s0 + 5*s1 + 2*s2)/6
    movsd   56(%rsp), %xmm2
    mulsd   .Lc5(%rip), %xmm2
    movsd   48(%rsp), %xmm1
    subsd   %xmm1, %xmm2
    movsd   64(%rsp), %xmm1
    mulsd   .Lc2(%rip), %xmm1
    addsd   %xmm1, %xmm2
    mulsd   .Lc16(%rip), %xmm2
    mulsd   %xmm13, %xmm2            # w1*poly1l

    # poly2l = (2*s1 + 5*s2 - s3)/6
    movsd   56(%rsp), %xmm1
    mulsd   .Lc2(%rip), %xmm1
    movsd   64(%rsp), %xmm3
    mulsd   .Lc5(%rip), %xmm3
    addsd   %xmm3, %xmm1
    movsd   72(%rsp), %xmm3
    subsd   %xmm3, %xmm1
    mulsd   .Lc16(%rip), %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm1, %xmm2

    # poly3l = (11*s2 - 7*s3 + 2*s4)/6
    movsd   64(%rsp), %xmm1
    mulsd   .Lc11(%rip), %xmm1
    movsd   72(%rsp), %xmm3
    mulsd   .Lc7(%rip), %xmm3
    subsd   %xmm3, %xmm1
    movsd   80(%rsp), %xmm3
    mulsd   .Lc2(%rip), %xmm3
    addsd   %xmm3, %xmm1
    mulsd   .Lc16(%rip), %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm2             # xmm2 = l_raw

    # xmm0 = r_raw, xmm2 = l_raw. blend with flat.
    movsd   32(%rsp), %xmm3          # f
    movsd   40(%rsp), %xmm4          # 1-f
    movsd   64(%rsp), %xmm5          # s2

    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6             # f*r
    movapd  %xmm5, %xmm7
    mulsd   %xmm4, %xmm7             # (1-f)*s2
    addsd   %xmm7, %xmm6             # xmm6 = r final (pre monotonicity check)

    movapd  %xmm2, %xmm8
    mulsd   %xmm3, %xmm8             # f*l
    movapd  %xmm5, %xmm9
    mulsd   %xmm4, %xmm9             # (1-f)*s2
    addsd   %xmm9, %xmm8             # xmm8 = l final (pre monotonicity check)

    # if (r - s2) * (s2 - l) <= 0: r <- s2; l <- s2
    movapd  %xmm6, %xmm10
    subsd   %xmm5, %xmm10            # r - s2
    movapd  %xmm5, %xmm11
    subsd   %xmm8, %xmm11            # s2 - l
    mulsd   %xmm11, %xmm10           # product

    xorpd   %xmm12, %xmm12
    comisd  %xmm12, %xmm10           # compare product to 0
    ja      .Lkeep_rl                # product > 0 -> keep r,l as computed
    movapd  %xmm5, %xmm6             # r <- s2
    movapd  %xmm5, %xmm8             # l <- s2
.Lkeep_rl:

    mov     16(%rsp), %rcx           # qm cell ptr
    mov     24(%rsp), %rdx           # qp cell ptr
    mov     %r8, %rax
    shl     $3, %rax
    movsd   %xmm6, (%rdx,%rax)       # qp[v] = r
    movsd   %xmm8, (%rcx,%rax)       # qm[v] = l

    inc     %r8d
    jmp     .Linner_v

.Lclamp:
    mov     16(%rsp), %rcx           # qm cell ptr
    mov     24(%rsp), %rdx           # qp cell ptr

    movsd   0(%rsp), %xmm0           # smalldens
    movsd   8(%rsp), %xmm1           # smallpres

    movsd   (%rcx), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rcx)
    movsd   (%rdx), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx)

    movsd   32(%rcx), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rcx)
    movsd   32(%rdx), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%rdx)

    inc     %rbx
    jmp     .Louter

.Lfunc_done:
    add     $96, %rsp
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
.Lone:      .double 1.0
.Leps:      .double 1e-36
.Lc1312:    .double 1.0833333333333333
.Lc14:      .double 0.25
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc2:       .double 2.0
.Lc5:       .double 5.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc16:      .double 0.16666666666666666
.Ld1r:      .double 0.1
.Ld2r:      .double 0.6
.Ld3r:      .double 0.3
.Ld1l:      .double 0.3
.Ld2l:      .double 0.6
.Ld3l:      .double 0.1
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
