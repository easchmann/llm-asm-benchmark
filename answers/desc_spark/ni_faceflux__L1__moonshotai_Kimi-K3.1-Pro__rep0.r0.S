.macro MAKE_UF sreg, ureg, freg
    movsd   0(%\sreg), %xmm0
    movsd   8(%\sreg), %xmm1
    movsd   %xmm0, 0(%\ureg)

    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%\ureg)

    movsd   %xmm0, %xmm2
    mulsd   16(%\sreg), %xmm2
    movsd   %xmm2, 16(%\ureg)

    movsd   %xmm0, %xmm2
    mulsd   24(%\sreg), %xmm2
    movsd   %xmm2, 24(%\ureg)

    movsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   16(%\sreg), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%\sreg), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .Lhalf(%rip), %xmm2
    addsd   48(%\sreg), %xmm2
    movsd   %xmm2, 32(%\ureg)

    movsd   0(%\ureg), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 0(%\freg)

    movsd   8(%\ureg), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   32(%\sreg), %xmm3
    movsd   %xmm3, 8(%\freg)

    movsd   16(%\ureg), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 16(%\freg)

    movsd   24(%\ureg), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 24(%\freg)

    movsd   %xmm2, %xmm3
    addsd   32(%\sreg), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, 32(%\freg)
.endm

.text
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %rbx
    movq    %r8, %r15

    leaq    2(%rdi), %r10
    movq    %r10, %rax
    imulq   $120, %rax, %rax
    addq    $527, %rax
    andq    $-16, %rax
    subq    %rax, %rsp

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movq    %r10, 56(%rsp)

    leaq    512(%rsp), %rdx
    movq    %rdx, 32(%rsp)

    movq    %r10, %rax
    shlq    $3, %rax
    leaq    (%rdx,%rax,1), %rcx
    movq    %rcx, 40(%rsp)

    movq    %r10, %rax
    imulq   $56, %rax, %rax
    leaq    (%rcx,%rax,1), %rdx
    movq    %rdx, 48(%rsp)

    xorl    %eax, %eax
.Lflat_cells:
    cmpq    56(%rsp), %rax
    jge     .Lflat_done

    movq    %rax, %r11
    imulq   $56, %r11, %r11
    leaq    112(%r13,%r11,1), %r10

    movsd   88(%r10), %xmm0
    subsd   -24(%r10), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    movsd   144(%r10), %xmm1
    subsd   -80(%r10), %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    movsd   .L1em99(%rip), %xmm2
    maxsd   %xmm2, %xmm1

    movsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3

    movsd   40(%r10), %xmm4
    mulsd   32(%r10), %xmm4
    movsd   %xmm0, %xmm5
    divsd   %xmm4, %xmm5

    movsd   .Lc085(%rip), %xmm6
    subsd   %xmm3, %xmm6
    divsd   .Lc010(%rip), %xmm6
    minsd   .Lone(%rip), %xmm6
    xorpd   %xmm7, %xmm7
    maxsd   %xmm7, %xmm6

    movsd   .Lone(%rip), %xmm7
    movsd   64(%r10), %xmm1
    comisd  8(%r10), %xmm1
    jae     .Lflat_store

    movsd   .Lc075(%rip), %xmm1
    subsd   %xmm5, %xmm1
    divsd   .Lc050(%rip), %xmm1
    minsd   .Lone(%rip), %xmm1
    maxsd   %xmm6, %xmm1
    movsd   %xmm1, %xmm7

.Lflat_store:
    minsd   .Lone(%rip), %xmm7
    movq    32(%rsp), %r11
    movsd   %xmm7, (%r11,%rax,8)
    incq    %rax
    jmp     .Lflat_cells

.Lflat_done:
    xorl    %eax, %eax

.Lrecon_cells:
    cmpq    56(%rsp), %rax
    jge     .Lrecon_done

    movq    %rax, %r11
    imulq   $56, %r11, %r11
    leaq    112(%r13,%r11,1), %r10
    xorl    %ecx, %ecx

.Lrecon_vars:
    cmpq    $7, %rcx
    jge     .Lrecon_clamp

    movq    %rcx, %r11
    shlq    $3, %r11

    movsd   -112(%r10,%r11,1), %xmm8
    movsd   -56(%r10,%r11,1), %xmm9
    movsd   0(%r10,%r11,1), %xmm10
    movsd   56(%r10,%r11,1), %xmm11
    movsd   112(%r10,%r11,1), %xmm12

    movsd   %xmm8, %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    movsd   %xmm9, %xmm1
    mulsd   .Lseven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm10, %xmm1
    mulsd   .Leleven(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lsix(%rip), %xmm0
    movsd   %xmm0, 96(%rsp)

    xorpd   %xmm0, %xmm0
    subsd   %xmm9, %xmm0
    movsd   %xmm10, %xmm1
    mulsd   .Lfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   .Ltwo(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lsix(%rip), %xmm0
    movsd   %xmm0, 104(%rsp)

    movsd   %xmm10, %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    movsd   %xmm11, %xmm1
    mulsd   .Lfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm12, %xmm0
    divsd   .Lsix(%rip), %xmm0
    movsd   %xmm0, 112(%rsp)

    xorpd   %xmm0, %xmm0
    subsd   %xmm8, %xmm0
    movsd   %xmm9, %xmm1
    mulsd   .Lfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm10, %xmm1
    mulsd   .Ltwo(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lsix(%rip), %xmm0
    movsd   %xmm0, 120(%rsp)

    movsd   %xmm9, %xmm0
    mulsd   .Ltwo(%rip), %xmm0
    movsd   %xmm10, %xmm1
    mulsd   .Lfive(%rip), %xmm1
    addsd   %xmm1, %xmm0
    subsd   %xmm11, %xmm0
    divsd   .Lsix(%rip), %xmm0
    movsd   %xmm0, 128(%rsp)

    movsd   %xmm10, %xmm0
    mulsd   .Leleven(%rip), %xmm0
    movsd   %xmm11, %xmm1
    mulsd   .Lseven(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm12, %xmm1
    mulsd   .Ltwo(%rip), %xmm1
    addsd   %xmm1, %xmm0
    divsd   .Lsix(%rip), %xmm0
    movsd   %xmm0, 136(%rsp)

    movsd   %xmm8, %xmm0
    movsd   %xmm9, %xmm1
    mulsd   .Ltwo(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm10, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lthirteen_twelfths(%rip), %xmm0

    movsd   %xmm8, %xmm1
    movsd   %xmm9, %xmm2
    mulsd   .Lfour(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm10, %xmm2
    mulsd   .Lthree(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 144(%rsp)

    movsd   %xmm9, %xmm0
    movsd   %xmm10, %xmm1
    mulsd   .Ltwo(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm11, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lthirteen_twelfths(%rip), %xmm0

    movsd   %xmm9, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 152(%rsp)

    movsd   %xmm10, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   .Ltwo(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lthirteen_twelfths(%rip), %xmm0

    movsd   %xmm10, %xmm1
    mulsd   .Lthree(%rip), %xmm1
    movsd   %xmm11, %xmm2
    mulsd   .Lfour(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   %xmm12, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lquarter(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 160(%rsp)

    movsd   144(%rsp), %xmm13
    subsd   160(%rsp), %xmm13
    andpd   .Labs_mask(%rip), %xmm13

    movsd   144(%rsp), %xmm0
    addsd   .L1em36(%rip), %xmm0
    movsd   %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 168(%rsp)

    movsd   152(%rsp), %xmm0
    addsd   .L1em36(%rip), %xmm0
    movsd   %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 176(%rsp)

    movsd   160(%rsp), %xmm0
    addsd   .L1em36(%rip), %xmm0
    movsd   %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   .Lone(%rip), %xmm1
    movsd   %xmm1, 184(%rsp)

    movsd   168(%rsp), %xmm0
    mulsd   .Ld01(%rip), %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   .Ld06(%rip), %xmm1
    movsd   184(%rsp), %xmm2
    mulsd   .Ld03(%rip), %xmm2

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    movsd   %xmm0, %xmm4
    mulsd   96(%rsp), %xmm4
    movsd   %xmm1, %xmm5
    mulsd   104(%rsp), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm2, %xmm5
    mulsd   112(%rsp), %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, %xmm14

    movsd   168(%rsp), %xmm0
    mulsd   .Ld03(%rip), %xmm0
    movsd   176(%rsp), %xmm1
    mulsd   .Ld06(%rip), %xmm1
    movsd   184(%rsp), %xmm2
    mulsd   .Ld01(%rip), %xmm2

    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    movsd   %xmm0, %xmm4
    mulsd   120(%rsp), %xmm4
    movsd   %xmm1, %xmm5
    mulsd   128(%rsp), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm2, %xmm5
    mulsd   136(%rsp), %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, %xmm15

    movq    32(%rsp), %rdx
    movsd   (%rdx,%rax,8), %xmm13
    movsd   .Lone(%rip), %xmm3
    subsd   %xmm13, %xmm3

    mulsd   %xmm13, %xmm15
    movsd   %xmm10, %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm15

    mulsd   %xmm13, %xmm14
    movsd   %xmm10, %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm14

    movsd   %xmm14, %xmm0
    subsd   %xmm10, %xmm0
    movsd   %xmm10, %xmm1
    subsd   %xmm15, %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lrecon_central
    jmp     .Lrecon_store

.Lrecon_central:
    movsd   %xmm10, %xmm14
    movsd   %xmm10, %xmm15

.Lrecon_store:
    movq    %rax, %rdx
    imulq   $7, %rdx, %rdx
    addq    %rcx, %rdx

    movq    40(%rsp), %rdi
    movsd   %xmm15, (%rdi,%rdx,8)
    movq    48(%rsp), %rdi
    movsd   %xmm14, (%rdi,%rdx,8)

    incq    %rcx
    jmp     .Lrecon_vars

.Lrecon_clamp:
    movq    %rax, %rdx
    imulq   $56, %rdx, %rdx

    movq    40(%rsp), %rdi
    addq    %rdx, %rdi
    movq    48(%rsp), %rsi
    addq    %rdx, %rsi

    movsd   0(%rdi), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 0(%rdi)
    movsd   32(%rdi), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 32(%rdi)

    movsd   0(%rsi), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 0(%rsi)
    movsd   32(%rsi), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 32(%rsi)

    incq    %rax
    jmp     .Lrecon_cells

.Lrecon_done:
    movq    $0, 64(%rsp)

.Lface_loop:
    movq    64(%rsp), %rax
    cmpq    %r12, %rax
    jg      .Lall_done

    imulq   $56, %rax, %rdx

    movq    48(%rsp), %r10
    addq    %rdx, %r10
    movq    %r10, 72(%rsp)

    movq    40(%rsp), %r11
    addq    %rdx, %r11
    addq    $56, %r11
    movq    %r11, 80(%rsp)

    movsd   0(%r10), %xmm0
    minsd   0(%r11), %xmm0
    minsd   32(%r10), %xmm0
    minsd   32(%r11), %xmm0
    comisd  0(%rsp), %xmm0
    jb      .Lzero_flux

    movsd   40(%r10), %xmm0
    mulsd   32(%r10), %xmm0
    divsd   0(%r10), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, %xmm13

    movsd   40(%r11), %xmm0
    mulsd   32(%r11), %xmm0
    divsd   0(%r11), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, %xmm14

    movsd   8(%r10), %xmm1
    subsd   %xmm13, %xmm1
    movsd   8(%r11), %xmm2
    subsd   %xmm14, %xmm2
    minsd   %xmm2, %xmm1
    movsd   %xmm1, 376(%rsp)

    movsd   8(%r10), %xmm1
    addsd   %xmm13, %xmm1
    movsd   8(%r11), %xmm2
    addsd   %xmm14, %xmm2
    maxsd   %xmm2, %xmm1
    movsd   %xmm1, 384(%rsp)

    leaq    96(%rsp), %r8
    leaq    192(%rsp), %r9
    MAKE_UF r10, r8, r9

    leaq    144(%rsp), %r8
    leaq    240(%rsp), %r9
    MAKE_UF r11, r8, r9

    testq   %rbx, %rbx
    jz      .Lregular_waves

    movq    64(%rsp), %rax
    movq    (%r14,%rax,8), %rdx
    testq   %rdx, %rdx
    jne     .Lhybrid_waves
    movq    8(%r14,%rax,8), %rdx
    testq   %rdx, %rdx
    jne     .Lhybrid_waves

.Lregular_waves:
    movsd   376(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lcopy_FL

    movsd   384(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_FR
    jmp     .Lhllc

.Lhybrid_waves:
    movsd   376(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcopy_FL

    movsd   384(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_FR
    jmp     .Lhll

.Lcopy_FL:
    leaq    192(%rsp), %rsi
    jmp     .Lcopy_selected

.Lcopy_FR:
    leaq    240(%rsp), %rsi

.Lcopy_selected:
    xorl    %ecx, %ecx
.Lcopy_loop:
    movsd   (%rsi,%rcx,8), %xmm0
    movsd   %xmm0, 336(%rsp,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lcopy_loop
    jmp     .Lviscosity

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 336(%rsp)
    movsd   %xmm0, 344(%rsp)
    movsd   %xmm0, 352(%rsp)
    movsd   %xmm0, 360(%rsp)
    movsd   %xmm0, 368(%rsp)
    jmp     .Lviscosity

.Lhll:
    movsd   384(%rsp), %xmm13
    movsd   376(%rsp), %xmm14
    movsd   %xmm13, %xmm15
    subsd   %xmm14, %xmm15
    movsd   %xmm13, %xmm12
    mulsd   %xmm14, %xmm12

    xorl    %ecx, %ecx
.Lhll_loop:
    movsd   192(%rsp,%rcx,8), %xmm0
    mulsd   %xmm13, %xmm0

    movsd   240(%rsp,%rcx,8), %xmm1
    mulsd   %xmm14, %xmm1
    subsd   %xmm1, %xmm0

    movsd   144(%rsp,%rcx,8), %xmm1
    subsd   96(%rsp,%rcx,8), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0

    divsd   %xmm15, %xmm0
    movsd   %xmm0, 336(%rsp,%rcx,8)

    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lhll_loop
    jmp     .Lviscosity

.Lhllc:
    movq    72(%rsp), %rax
    movsd   0(%rax), %xmm0
    movsd   376(%rsp), %xmm1
    subsd   8(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 432(%rsp)

    movq    80(%rsp), %rax
    movsd   0(%rax), %xmm0
    movsd   384(%rsp), %xmm1
    subsd   8(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)

    movsd   440(%rsp), %xmm0
    mulsd   8(%rax), %xmm0

    movq    72(%rsp), %rdx
    movsd   432(%rsp), %xmm1
    mulsd   8(%rdx), %xmm1
    subsd   %xmm1, %xmm0
    addsd   32(%rdx), %xmm0

    movq    80(%rsp), %rax
    subsd   32(%rax), %xmm0

    movsd   440(%rsp), %xmm1
    subsd   432(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 392(%rsp)

    movq    72(%rsp), %rax
    movsd   432(%rsp), %xmm0
    movsd   392(%rsp), %xmm1
    subsd   8(%rax), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   32(%rax), %xmm0
    movsd   %xmm0, 400(%rsp)

    movsd   392(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lstar_left

    movq    80(%rsp), %rax
    leaq    144(%rsp), %rdx
    leaq    240(%rsp), %rcx
    movsd   384(%rsp), %xmm2
    jmp     .Lstar_selected

.Lstar_left:
    movq    72(%rsp), %rax
    leaq    96(%rsp), %rdx
    leaq    192(%rsp), %rcx
    movsd   376(%rsp), %xmm2

.Lstar_selected:
    movsd   %xmm2, 408(%rsp)

    movsd   %xmm2, %xmm0
    subsd   8(%rax), %xmm0
    movsd   %xmm0, 416(%rsp)

    movsd   %xmm2, %xmm0
    subsd   392(%rsp), %xmm0
    movsd   %xmm0, 424(%rsp)

    movsd   0(%rax), %xmm0
    mulsd   416(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 288(%rsp)

    movsd   %xmm0, %xmm1
    mulsd   392(%rsp), %xmm1
    movsd   %xmm1, 296(%rsp)

    movsd   16(%rdx), %xmm0
    mulsd   416(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)

    movsd   24(%rdx), %xmm0
    mulsd   416(%rsp), %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)

    movsd   32(%rdx), %xmm0
    mulsd   416(%rsp), %xmm0

    movsd   400(%rsp), %xmm1
    mulsd   392(%rsp), %xmm1
    addsd   %xmm1, %xmm0

    movsd   32(%rax), %xmm1
    mulsd   8(%rax), %xmm1
    subsd   %xmm1, %xmm0
    divsd   424(%rsp), %xmm0
    movsd   %xmm0, 320(%rsp)

    xorl    %esi, %esi
.Lstar_flux_loop:
    movsd   (%rcx,%rsi,8), %xmm0
    movsd   288(%rsp,%rsi,8), %xmm1
    subsd   (%rdx,%rsi,8), %xmm1
    mulsd   408(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 336(%rsp,%rsi,8)

    incq    %rsi
    cmpq    $5, %rsi
    jl      .Lstar_flux_loop

.Lviscosity:
    movsd   24(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .Lstore_face

    movq    64(%rsp), %rax
    imulq   $56, %rax, %rdx
    leaq    112(%r13,%rdx,1), %r10
    leaq    168(%r13,%rdx,1), %r11

    movsd   8(%r10), %xmm0
    subsd   8(%r11), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   24(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)

    leaq    96(%rsp), %r8
    leaq    192(%rsp), %r9
    MAKE_UF r10, r8, r9

    leaq    144(%rsp), %r8
    leaq    240(%rsp), %r9
    MAKE_UF r11, r8, r9

    xorl    %ecx, %ecx
.Lvisc_loop:
    movsd   96(%rsp,%rcx,8), %xmm0
    subsd   144(%rsp,%rcx,8), %xmm0
    mulsd   456(%rsp), %xmm0

    movsd   336(%rsp,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 336(%rsp,%rcx,8)

    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lvisc_loop

.Lstore_face:
    movq    64(%rsp), %rax
    imulq   $40, %rax, %rdx
    leaq    (%r15,%rdx,1), %rdi

    xorl    %ecx, %ecx
.Lstore_loop:
    movsd   336(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    $5, %rcx
    jl      .Lstore_loop

    incq    64(%rsp)
    jmp     .Lface_loop

.Lall_done:
    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

.p2align 3
.L1em99:
    .double 1.0e-99
.L1em36:
    .double 1.0e-36
.Lone:
    .double 1.0
.Ltwo:
    .double 2.0
.Lthree:
    .double 3.0
.Lfour:
    .double 4.0
.Lfive:
    .double 5.0
.Lsix:
    .double 6.0
.Lseven:
    .double 7.0
.Leleven:
    .double 11.0
.Lhalf:
    .double 0.5
.Lquarter:
    .double 0.25
.Lthirteen_twelfths:
    .double 1.0833333333333333333333333333333333
.Ld01:
    .double 0.1
.Ld03:
    .double 0.3
.Ld06:
    .double 0.6
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50

.section .note.GNU-stack,"",@progbits
