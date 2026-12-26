    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

# Exponent-free helper macros
.macro CK reg
    addsd   .LK_eps36(%rip), \reg
    movapd  %xmm8, %xmm9
    divsd   \reg, %xmm9
    addsd   .LK_one(%rip), %xmm9
    movapd  %xmm9, \reg
.endm

.macro SIDE s, U, F, C
    movsd   \s+40(%rsp), %xmm0
    mulsd   \s+32(%rsp), %xmm0
    divsd   \s+0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, \C(%rsp)
    movsd   \s+0(%rsp), %xmm1
    movsd   \s+8(%rsp), %xmm2
    movsd   \s+16(%rsp), %xmm3
    movsd   \s+24(%rsp), %xmm4
    movsd   %xmm1, \U+0(%rsp)
    movapd  %xmm1, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, \U+8(%rsp)
    movapd  %xmm1, %xmm6
    mulsd   %xmm3, %xmm6
    movsd   %xmm6, \U+16(%rsp)
    movapd  %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, \U+24(%rsp)
    movapd  %xmm2, %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm4, %xmm9
    mulsd   %xmm4, %xmm9
    addsd   %xmm9, %xmm8
    movapd  %xmm1, %xmm9
    mulsd   .LK_half(%rip), %xmm9
    mulsd   %xmm8, %xmm9
    addsd   \s+48(%rsp), %xmm9
    movsd   %xmm9, \U+32(%rsp)
    movsd   %xmm5, \F+0(%rsp)
    mulsd   %xmm2, %xmm5
    addsd   \s+32(%rsp), %xmm5
    movsd   %xmm5, \F+8(%rsp)
    mulsd   %xmm2, %xmm6
    movsd   %xmm6, \F+16(%rsp)
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, \F+24(%rsp)
    addsd   \s+32(%rsp), %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm9, \F+32(%rsp)
.endm

.macro VCONS off, U
    movsd   \off+0(%r9), %xmm3
    movsd   \off+8(%r9), %xmm4
    movsd   \off+16(%r9), %xmm5
    movsd   \off+24(%r9), %xmm6
    movsd   %xmm3, \U+0(%rsp)
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, \U+8(%rsp)
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm7, \U+16(%rsp)
    movapd  %xmm3, %xmm7
    mulsd   %xmm6, %xmm7
    movsd   %xmm7, \U+24(%rsp)
    mulsd   %xmm4, %xmm4
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    mulsd   %xmm3, %xmm4
    mulsd   .LK_half(%rip), %xmm4
    addsd   \off+48(%r9), %xmm4
    movsd   %xmm4, \U+32(%rsp)
.endm

ni_faceflux:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $448, %rsp
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %rbp
    mov     %r8, %r15
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    mov     $-1, %rbx

.Lcell:
    lea     1(%rbx), %r9
    imul    $56, %r9, %r9
    add     %r13, %r9
    # flattening coefficient
    movsd   200(%r9), %xmm0
    subsd   88(%r9), %xmm0
    andpd   .LK_abs(%rip), %xmm0
    movsd   256(%r9), %xmm1
    subsd   32(%r9), %xmm1
    andpd   .LK_abs(%rip), %xmm1
    maxsd   .LK_tiny99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   152(%r9), %xmm3
    mulsd   144(%r9), %xmm3
    divsd   %xmm3, %xmm0
    movsd   .LK_one(%rip), %xmm15
    movsd   176(%r9), %xmm4
    ucomisd 120(%r9), %xmm4
    jae     .Lcoef_done
    movsd   .LK_085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .LK_010(%rip), %xmm5
    maxsd   .LK_zero(%rip), %xmm5
    minsd   .LK_one(%rip), %xmm5
    movsd   .LK_075(%rip), %xmm6
    subsd   %xmm0, %xmm6
    divsd   .LK_050(%rip), %xmm6
    minsd   .LK_one(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    minsd   .LK_one(%rip), %xmm5
    movapd  %xmm5, %xmm15
.Lcoef_done:
    xor     %r10d, %r10d
.Lvar:
    movsd   (%r9,%r10), %xmm0
    movsd   56(%r9,%r10), %xmm1
    movsd   112(%r9,%r10), %xmm2
    movsd   168(%r9,%r10), %xmm3
    movsd   224(%r9,%r10), %xmm4
    # b1
    movapd  %xmm0, %xmm5
    addsd   %xmm2, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LK_1312(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .LK_4(%rip), %xmm6
    movapd  %xmm2, %xmm7
    mulsd   .LK_3(%rip), %xmm7
    movapd  %xmm0, %xmm8
    subsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LK_025(%rip), %xmm8
    addsd   %xmm8, %xmm5
    # b2
    movapd  %xmm1, %xmm6
    addsd   %xmm3, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LK_1312(%rip), %xmm6
    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LK_025(%rip), %xmm8
    addsd   %xmm8, %xmm6
    # b3
    movapd  %xmm2, %xmm7
    addsd   %xmm4, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LK_1312(%rip), %xmm7
    movapd  %xmm2, %xmm8
    mulsd   .LK_3(%rip), %xmm8
    movapd  %xmm3, %xmm9
    mulsd   .LK_4(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LK_025(%rip), %xmm8
    addsd   %xmm8, %xmm7
    # tau
    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .LK_abs(%rip), %xmm8
    CK      %xmm5
    CK      %xmm6
    CK      %xmm7
    # right-face value
    movapd  %xmm5, %xmm8
    mulsd   .LK_01(%rip), %xmm8
    movapd  %xmm6, %xmm9
    mulsd   .LK_06(%rip), %xmm9
    movapd  %xmm7, %xmm10
    mulsd   .LK_03(%rip), %xmm10
    movapd  %xmm8, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm10, %xmm14
    movapd  %xmm0, %xmm11
    mulsd   .LK_2(%rip), %xmm11
    movapd  %xmm1, %xmm12
    mulsd   .LK_7(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movapd  %xmm2, %xmm12
    mulsd   .LK_11(%rip), %xmm12
    addsd   %xmm12, %xmm11
    divsd   .LK_6(%rip), %xmm11
    mulsd   %xmm8, %xmm11
    movapd  %xmm11, %xmm13
    movapd  %xmm2, %xmm11
    mulsd   .LK_5(%rip), %xmm11
    movapd  %xmm3, %xmm12
    mulsd   .LK_2(%rip), %xmm12
    addsd   %xmm12, %xmm11
    subsd   %xmm1, %xmm11
    divsd   .LK_6(%rip), %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm13
    movapd  %xmm2, %xmm11
    mulsd   .LK_2(%rip), %xmm11
    movapd  %xmm3, %xmm12
    mulsd   .LK_5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    subsd   %xmm4, %xmm11
    divsd   .LK_6(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm13
    divsd   %xmm14, %xmm13
    mulsd   %xmm15, %xmm13
    movsd   .LK_one(%rip), %xmm12
    subsd   %xmm15, %xmm12
    mulsd   %xmm2, %xmm12
    addsd   %xmm12, %xmm13
    movsd   %xmm13, 216(%rsp)
    # left-face value
    movapd  %xmm5, %xmm8
    mulsd   .LK_03(%rip), %xmm8
    movapd  %xmm6, %xmm9
    mulsd   .LK_06(%rip), %xmm9
    movapd  %xmm7, %xmm10
    mulsd   .LK_01(%rip), %xmm10
    movapd  %xmm8, %xmm14
    addsd   %xmm9, %xmm14
    addsd   %xmm10, %xmm14
    movapd  %xmm1, %xmm11
    mulsd   .LK_5(%rip), %xmm11
    movapd  %xmm2, %xmm12
    mulsd   .LK_2(%rip), %xmm12
    addsd   %xmm12, %xmm11
    subsd   %xmm0, %xmm11
    divsd   .LK_6(%rip), %xmm11
    mulsd   %xmm8, %xmm11
    movapd  %xmm11, %xmm13
    movapd  %xmm1, %xmm11
    mulsd   .LK_2(%rip), %xmm11
    movapd  %xmm2, %xmm12
    mulsd   .LK_5(%rip), %xmm12
    addsd   %xmm12, %xmm11
    subsd   %xmm3, %xmm11
    divsd   .LK_6(%rip), %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm11, %xmm13
    movapd  %xmm2, %xmm11
    mulsd   .LK_11(%rip), %xmm11
    movapd  %xmm3, %xmm12
    mulsd   .LK_7(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movapd  %xmm4, %xmm12
    mulsd   .LK_2(%rip), %xmm12
    addsd   %xmm12, %xmm11
    divsd   .LK_6(%rip), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   %xmm11, %xmm13
    divsd   %xmm14, %xmm13
    mulsd   %xmm15, %xmm13
    movsd   .LK_one(%rip), %xmm12
    subsd   %xmm15, %xmm12
    mulsd   %xmm2, %xmm12
    addsd   %xmm12, %xmm13
    # monotonicity check
    movsd   216(%rsp), %xmm11
    movapd  %xmm11, %xmm12
    subsd   %xmm2, %xmm12
    movapd  %xmm2, %xmm9
    subsd   %xmm13, %xmm9
    mulsd   %xmm9, %xmm12
    pxor    %xmm9, %xmm9
    ucomisd %xmm12, %xmm9
    jb      .Lkeep
    movapd  %xmm2, %xmm11
    movapd  %xmm2, %xmm13
.Lkeep:
    movsd   %xmm13, 96(%rsp,%r10)
    movsd   %xmm11, 152(%rsp,%r10)
    add     $8, %r10
    cmp     $56, %r10
    jb      .Lvar

    # floors
    movsd   8(%rsp), %xmm0
    movsd   96(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 96(%rsp)
    movsd   152(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 152(%rsp)
    movsd   16(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 128(%rsp)
    movsd   184(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 184(%rsp)

    test    %rbx, %rbx
    js      .Lcopy

    # ---- Riemann solver at face rbx ----
    movsd   40(%rsp), %xmm0
    movsd   96(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   72(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   128(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   0(%rsp), %xmm2
    ucomisd %xmm0, %xmm2
    ja      .Lzero

    SIDE    40, 232, 312, 392
    SIDE    96, 272, 352, 400

    movsd   48(%rsp), %xmm0
    subsd   392(%rsp), %xmm0
    movsd   104(%rsp), %xmm1
    subsd   400(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 408(%rsp)
    movsd   48(%rsp), %xmm0
    addsd   392(%rsp), %xmm0
    movsd   104(%rsp), %xmm1
    addsd   400(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 416(%rsp)

    test    %rbp, %rbp
    jz      .Lhllc
    mov     (%r14,%rbx,8), %rax
    or      8(%r14,%rbx,8), %rax
    jz      .Lhllc

    # HLL
    movsd   408(%rsp), %xmm1
    movsd   416(%rsp), %xmm0
    pxor    %xmm4, %xmm4
    ucomisd %xmm4, %xmm1
    ja      .LcopyFL
    ucomisd %xmm0, %xmm4
    ja      .LcopyFR
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movapd  %xmm0, %xmm3
    subsd   %xmm1, %xmm3
    xor     %r10d, %r10d
1:
    movapd  %xmm0, %xmm5
    mulsd   312(%rsp,%r10), %xmm5
    movsd   352(%rsp,%r10), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   272(%rsp,%r10), %xmm6
    subsd   232(%rsp,%r10), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, (%r15,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jb      1b
    jmp     .Lvisc

.Lhllc:
    movsd   408(%rsp), %xmm1
    movsd   416(%rsp), %xmm0
    pxor    %xmm4, %xmm4
    ucomisd %xmm4, %xmm1
    jae     .LcopyFL
    ucomisd %xmm0, %xmm4
    ja      .LcopyFR
    movapd  %xmm1, %xmm2
    subsd   48(%rsp), %xmm2
    mulsd   40(%rsp), %xmm2
    movapd  %xmm0, %xmm3
    subsd   104(%rsp), %xmm3
    mulsd   96(%rsp), %xmm3
    movapd  %xmm3, %xmm5
    mulsd   104(%rsp), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   48(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    addsd   72(%rsp), %xmm5
    subsd   128(%rsp), %xmm5
    movapd  %xmm3, %xmm6
    subsd   %xmm2, %xmm6
    divsd   %xmm6, %xmm5            # qs
    movapd  %xmm5, %xmm6
    subsd   48(%rsp), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   72(%rsp), %xmm6         # ps
    ucomisd %xmm4, %xmm5
    jb      .Lright
    movapd  %xmm1, %xmm7
    mov     $312, %eax
    mov     $232, %edx
    mov     $40, %ecx
    jmp     .Lstar
.Lright:
    movapd  %xmm0, %xmm7
    mov     $352, %eax
    mov     $272, %edx
    mov     $96, %ecx
.Lstar:
    movsd   0(%rsp,%rcx), %xmm0
    movsd   8(%rsp,%rcx), %xmm1
    movapd  %xmm7, %xmm2
    subsd   %xmm1, %xmm2            # k
    movapd  %xmm7, %xmm3
    subsd   %xmm5, %xmm3            # d
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    divsd   %xmm3, %xmm4            # star0
    movapd  %xmm4, %xmm8
    subsd   0(%rsp,%rdx), %xmm8
    mulsd   %xmm7, %xmm8
    addsd   0(%rsp,%rax), %xmm8
    movsd   %xmm8, 0(%r15)
    movapd  %xmm4, %xmm8
    mulsd   %xmm5, %xmm8
    subsd   8(%rsp,%rdx), %xmm8
    mulsd   %xmm7, %xmm8
    addsd   8(%rsp,%rax), %xmm8
    movsd   %xmm8, 8(%r15)
    movapd  %xmm4, %xmm8
    mulsd   16(%rsp,%rcx), %xmm8
    subsd   16(%rsp,%rdx), %xmm8
    mulsd   %xmm7, %xmm8
    addsd   16(%rsp,%rax), %xmm8
    movsd   %xmm8, 16(%r15)
    movapd  %xmm4, %xmm8
    mulsd   24(%rsp,%rcx), %xmm8
    subsd   24(%rsp,%rdx), %xmm8
    mulsd   %xmm7, %xmm8
    addsd   24(%rsp,%rax), %xmm8
    movsd   %xmm8, 24(%r15)
    movsd   32(%rsp,%rdx), %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm6, %xmm9
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm8
    movsd   32(%rsp,%rcx), %xmm9
    mulsd   %xmm1, %xmm9
    subsd   %xmm9, %xmm8
    divsd   %xmm3, %xmm8
    subsd   32(%rsp,%rdx), %xmm8
    mulsd   %xmm7, %xmm8
    addsd   32(%rsp,%rax), %xmm8
    movsd   %xmm8, 32(%r15)
    jmp     .Lvisc

.LcopyFL:
    xor     %r10d, %r10d
3:
    movsd   312(%rsp,%r10), %xmm0
    movsd   %xmm0, (%r15,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jb      3b
    jmp     .Lvisc
.LcopyFR:
    xor     %r10d, %r10d
4:
    movsd   352(%rsp,%r10), %xmm0
    movsd   %xmm0, (%r15,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jb      4b
    jmp     .Lvisc

.Lzero:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)

.Lvisc:
    movsd   24(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .Ldovisc
    jnp     .Lface_end
.Ldovisc:
    movsd   64(%r9), %xmm2
    subsd   120(%r9), %xmm2
    maxsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2
    VCONS   56, 232
    VCONS   112, 272
    xor     %r10d, %r10d
2:
    movsd   232(%rsp,%r10), %xmm3
    subsd   272(%rsp,%r10), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r15,%r10), %xmm3
    movsd   %xmm3, (%r15,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jb      2b
.Lface_end:
    add     $40, %r15

.Lcopy:
    xor     %r10d, %r10d
5:
    movsd   152(%rsp,%r10), %xmm0
    movsd   %xmm0, 40(%rsp,%r10)
    add     $8, %r10
    cmp     $56, %r10
    jb      5b
    inc     %rbx
    cmp     %r12, %rbx
    jle     .Lcell

    add     $448, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
.LK_abs:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LK_one:    .double 1.0
.LK_zero:   .double 0.0
.LK_half:   .double 0.5
.LK_025:    .double 0.25
.LK_1312:   .double 1.08333333333333333333
.LK_eps36:  .double 1e-36
.LK_tiny99: .double 1e-99
.LK_085:    .double 0.85
.LK_010:    .double 0.10
.LK_075:    .double 0.75
.LK_050:    .double 0.50
.LK_01:     .double 0.1
.LK_03:     .double 0.3
.LK_06:     .double 0.6
.LK_2:      .double 2.0
.LK_3:      .double 3.0
.LK_4:      .double 4.0
.LK_5:      .double 5.0
.LK_6:      .double 6.0
.LK_7:      .double 7.0
.LK_11:     .double 11.0

    .section .note.GNU-stack,"",@progbits
