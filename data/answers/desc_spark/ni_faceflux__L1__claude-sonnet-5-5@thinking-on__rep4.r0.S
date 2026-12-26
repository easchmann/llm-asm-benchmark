    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

.macro MKUF base, sb, ub, fb
    movsd   \sb+0(\base), %xmm0
    movsd   \sb+8(\base), %xmm1
    movsd   \sb+16(\base), %xmm2
    movsd   \sb+24(\base), %xmm3
    movsd   \sb+32(\base), %xmm4
    movsd   \sb+48(\base), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7
    movapd  %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm0, %xmm10
    mulsd   half(%rip), %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm0, \ub+0(%rsp)
    movsd   %xmm6, \ub+8(%rsp)
    movsd   %xmm7, \ub+16(%rsp)
    movsd   %xmm8, \ub+24(%rsp)
    movsd   %xmm9, \ub+32(%rsp)
    movapd  %xmm0, %xmm10
    mulsd   %xmm1, %xmm10
    movapd  %xmm6, %xmm11
    mulsd   %xmm1, %xmm11
    addsd   %xmm4, %xmm11
    movapd  %xmm7, %xmm12
    mulsd   %xmm1, %xmm12
    movapd  %xmm8, %xmm13
    mulsd   %xmm1, %xmm13
    movapd  %xmm9, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm10, \fb+0(%rsp)
    movsd   %xmm11, \fb+8(%rsp)
    movsd   %xmm12, \fb+16(%rsp)
    movsd   %xmm13, \fb+24(%rsp)
    movsd   %xmm14, \fb+32(%rsp)
.endm

.macro FS reg, off, dst
    movapd  \reg, %xmm0
    subsd   \off(%rdi), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   \off(%rdx), %xmm0
    movsd   %xmm0, \dst(%rsp)
.endm

ni_faceflux:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $512, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15
    xor     %ebx, %ebx

.Lface:
    imul    $56, %rbx, %rax
    lea     112(%r13,%rax), %rbp
    mov     %rbp, %r9
    lea     64(%rsp), %r10
    mov     $1, %r11d
    call    .Lbuild
    lea     56(%rbp), %r9
    lea     128(%rsp), %r10
    xor     %r11d, %r11d
    call    .Lbuild

    movsd   64(%rsp), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   96(%rsp), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   128(%rsp), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 128(%rsp)
    movsd   160(%rsp), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)

    movsd   64(%rsp), %xmm0
    minsd   128(%rsp), %xmm0
    minsd   96(%rsp), %xmm0
    minsd   160(%rsp), %xmm0
    movsd   0(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lnotzero
    xorpd   %xmm0, %xmm0
    xor     %ecx, %ecx
1:  movsd   %xmm0, 192(%rsp,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jb      1b
    jmp     .Lvisc

.Lnotzero:
    MKUF    %rsp, 64, 240, 336
    MKUF    %rsp, 128, 288, 384
    movsd   104(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    divsd   64(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   168(%rsp), %xmm1
    mulsd   160(%rsp), %xmm1
    divsd   128(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   72(%rsp), %xmm2
    movsd   136(%rsp), %xmm3
    movapd  %xmm2, %xmm4
    subsd   %xmm0, %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    minsd   %xmm5, %xmm4
    addsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm3
    maxsd   %xmm3, %xmm2
    movapd  %xmm4, %xmm0
    movapd  %xmm2, %xmm1
    xorpd   %xmm2, %xmm2
    test    %r15, %r15
    jz      .Lhllc
    mov     (%r14,%rbx,8), %rax
    or      8(%r14,%rbx,8), %rax
    jz      .Lhllc
    /* hybrid HLL */
    ucomisd %xmm2, %xmm0
    ja      .LcopyFL
    ucomisd %xmm1, %xmm2
    ja      .LcopyFR
    movapd  %xmm1, %xmm3
    mulsd   %xmm0, %xmm3
    movapd  %xmm1, %xmm4
    subsd   %xmm0, %xmm4
    xor     %ecx, %ecx
2:  movapd  %xmm1, %xmm5
    mulsd   336(%rsp,%rcx,8), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   384(%rsp,%rcx,8), %xmm6
    subsd   %xmm6, %xmm5
    movsd   288(%rsp,%rcx,8), %xmm7
    subsd   240(%rsp,%rcx,8), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm5
    divsd   %xmm4, %xmm5
    movsd   %xmm5, 192(%rsp,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jb      2b
    jmp     .Lvisc

.Lhllc:
    ucomisd %xmm2, %xmm0
    jae     .LcopyFL
    ucomisd %xmm1, %xmm2
    ja      .LcopyFR
    movapd  %xmm0, %xmm2
    subsd   72(%rsp), %xmm2
    mulsd   64(%rsp), %xmm2
    movapd  %xmm1, %xmm3
    subsd   136(%rsp), %xmm3
    mulsd   128(%rsp), %xmm3
    movapd  %xmm3, %xmm4
    mulsd   136(%rsp), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   72(%rsp), %xmm5
    subsd   %xmm5, %xmm4
    addsd   96(%rsp), %xmm4
    subsd   160(%rsp), %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm5, %xmm4
    movapd  %xmm4, %xmm5
    subsd   72(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   96(%rsp), %xmm5
    xorpd   %xmm6, %xmm6
    ucomisd %xmm6, %xmm4
    jae     3f
    lea     128(%rsp), %rsi
    lea     288(%rsp), %rdi
    lea     384(%rsp), %rdx
    movapd  %xmm1, %xmm6
    jmp     4f
3:  lea     64(%rsp), %rsi
    lea     240(%rsp), %rdi
    lea     336(%rsp), %rdx
    movapd  %xmm0, %xmm6
4:  movapd  %xmm6, %xmm7
    subsd   8(%rsi), %xmm7
    movapd  %xmm6, %xmm8
    subsd   %xmm4, %xmm8
    movsd   (%rsi), %xmm9
    mulsd   %xmm7, %xmm9
    divsd   %xmm8, %xmm9
    movapd  %xmm9, %xmm10
    mulsd   %xmm4, %xmm10
    movsd   16(%rdi), %xmm11
    mulsd   %xmm7, %xmm11
    divsd   %xmm8, %xmm11
    movsd   24(%rdi), %xmm12
    mulsd   %xmm7, %xmm12
    divsd   %xmm8, %xmm12
    movsd   32(%rdi), %xmm13
    mulsd   %xmm7, %xmm13
    movapd  %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    addsd   %xmm14, %xmm13
    movsd   32(%rsi), %xmm14
    mulsd   8(%rsi), %xmm14
    subsd   %xmm14, %xmm13
    divsd   %xmm8, %xmm13
    FS      %xmm9, 0, 192
    FS      %xmm10, 8, 200
    FS      %xmm11, 16, 208
    FS      %xmm12, 24, 216
    FS      %xmm13, 32, 224
    jmp     .Lvisc

.LcopyFL:
    lea     336(%rsp), %rsi
    jmp     .LcopyF
.LcopyFR:
    lea     384(%rsp), %rsi
.LcopyF:
    xor     %ecx, %ecx
5:  movsd   (%rsi,%rcx,8), %xmm0
    movsd   %xmm0, 192(%rsp,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jb      5b

.Lvisc:
    movsd   24(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lstore
    movsd   8(%rbp), %xmm1
    subsd   64(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 432(%rsp)
    MKUF    %rbp, 0, 240, 336
    MKUF    %rbp, 56, 288, 384
    movsd   432(%rsp), %xmm1
    xor     %ecx, %ecx
6:  movsd   240(%rsp,%rcx,8), %xmm0
    subsd   288(%rsp,%rcx,8), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   192(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, 192(%rsp,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jb      6b

.Lstore:
    imul    $40, %rbx, %rax
    add     %r8, %rax
    xor     %ecx, %ecx
7:  movsd   192(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, (%rax,%rcx,8)
    inc     %rcx
    cmp     $5, %rcx
    jb      7b
    inc     %rbx
    cmp     %r12, %rbx
    jbe     .Lface

    add     $512, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/* r9 = cell base, r10 = dest[7], r11 = side (0 left, 1 right) */
.Lbuild:
    mov     %r9, %rdi
    call    .Lflat
    movapd  %xmm0, %xmm2
    xor     %eax, %eax
8:  lea     (%r9,%rax,8), %rdi
    call    .Lrecon
    test    %r11, %r11
    jnz     9f
    movsd   %xmm0, (%r10,%rax,8)
    jmp     10f
9:  movsd   %xmm1, (%r10,%rax,8)
10: inc     %rax
    cmp     $7, %rax
    jb      8b
    ret

/* rdi = cell base; returns flat in xmm0 */
.Lflat:
    movsd   88(%rdi), %xmm0
    subsd   -24(%rdi), %xmm0
    andpd   absmask(%rip), %xmm0
    movsd   144(%rdi), %xmm1
    subsd   -80(%rdi), %xmm1
    andpd   absmask(%rip), %xmm1
    maxsd   tiny99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   40(%rdi), %xmm3
    mulsd   32(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    movsd   c085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   c01(%rip), %xmm5
    minsd   one(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   one(%rip), %xmm0
    movsd   64(%rdi), %xmm7
    ucomisd 8(%rdi), %xmm7
    jae     11f
    movsd   c075(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   c05(%rip), %xmm6
    minsd   one(%rip), %xmm6
    maxsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm0
11: minsd   one(%rip), %xmm0
    ret

/* rdi = &s2 (stride 56 bytes), xmm2 = flat; returns l in xmm0, r in xmm1 */
.Lrecon:
    movsd   -112(%rdi), %xmm4
    movsd   -56(%rdi), %xmm5
    movsd   (%rdi), %xmm6
    movsd   56(%rdi), %xmm7
    movsd   112(%rdi), %xmm8
    /* b1 */
    movapd  %xmm5, %xmm9
    mulsd   c2(%rip), %xmm9
    movapd  %xmm4, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   c13_12(%rip), %xmm10
    movapd  %xmm5, %xmm9
    mulsd   c4(%rip), %xmm9
    movapd  %xmm4, %xmm11
    subsd   %xmm9, %xmm11
    movapd  %xmm6, %xmm9
    mulsd   c3(%rip), %xmm9
    addsd   %xmm9, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   c025(%rip), %xmm11
    addsd   %xmm11, %xmm10
    /* b2 */
    movapd  %xmm6, %xmm9
    mulsd   c2(%rip), %xmm9
    movapd  %xmm5, %xmm11
    subsd   %xmm9, %xmm11
    addsd   %xmm7, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   c13_12(%rip), %xmm11
    movapd  %xmm5, %xmm12
    subsd   %xmm7, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   c025(%rip), %xmm12
    addsd   %xmm12, %xmm11
    /* b3 */
    movapd  %xmm7, %xmm9
    mulsd   c2(%rip), %xmm9
    movapd  %xmm6, %xmm12
    subsd   %xmm9, %xmm12
    addsd   %xmm8, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   c13_12(%rip), %xmm12
    movapd  %xmm6, %xmm9
    mulsd   c3(%rip), %xmm9
    movapd  %xmm7, %xmm13
    mulsd   c4(%rip), %xmm13
    subsd   %xmm13, %xmm9
    addsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   c025(%rip), %xmm9
    addsd   %xmm9, %xmm12
    /* tau */
    movapd  %xmm10, %xmm13
    subsd   %xmm12, %xmm13
    andpd   absmask(%rip), %xmm13
    movapd  %xmm10, %xmm15
    addsd   eps36(%rip), %xmm15
    movapd  %xmm13, %xmm0
    divsd   %xmm15, %xmm0
    addsd   one(%rip), %xmm0
    movapd  %xmm11, %xmm15
    addsd   eps36(%rip), %xmm15
    movapd  %xmm13, %xmm1
    divsd   %xmm15, %xmm1
    addsd   one(%rip), %xmm1
    movapd  %xmm12, %xmm15
    addsd   eps36(%rip), %xmm15
    movapd  %xmm13, %xmm3
    divsd   %xmm15, %xmm3
    addsd   one(%rip), %xmm3
    /* right weights */
    movapd  %xmm0, %xmm9
    mulsd   c01(%rip), %xmm9
    movapd  %xmm1, %xmm10
    mulsd   c06(%rip), %xmm10
    movapd  %xmm3, %xmm11
    mulsd   c03(%rip), %xmm11
    movapd  %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12
    divsd   %xmm12, %xmm9
    divsd   %xmm12, %xmm10
    divsd   %xmm12, %xmm11
    movapd  %xmm4, %xmm13
    mulsd   c2(%rip), %xmm13
    movapd  %xmm5, %xmm14
    mulsd   c7(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movapd  %xmm6, %xmm14
    mulsd   c11(%rip), %xmm14
    addsd   %xmm14, %xmm13
    divsd   c6(%rip), %xmm13
    mulsd   %xmm9, %xmm13
    movapd  %xmm6, %xmm14
    mulsd   c5(%rip), %xmm14
    subsd   %xmm5, %xmm14
    movapd  %xmm7, %xmm15
    mulsd   c2(%rip), %xmm15
    addsd   %xmm15, %xmm14
    divsd   c6(%rip), %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm6, %xmm14
    mulsd   c2(%rip), %xmm14
    movapd  %xmm7, %xmm15
    mulsd   c5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm8, %xmm14
    divsd   c6(%rip), %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13
    /* left weights */
    movapd  %xmm0, %xmm9
    mulsd   c03(%rip), %xmm9
    movapd  %xmm1, %xmm10
    mulsd   c06(%rip), %xmm10
    movapd  %xmm3, %xmm11
    mulsd   c01(%rip), %xmm11
    movapd  %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12
    divsd   %xmm12, %xmm9
    divsd   %xmm12, %xmm10
    divsd   %xmm12, %xmm11
    movapd  %xmm5, %xmm14
    mulsd   c5(%rip), %xmm14
    movapd  %xmm6, %xmm15
    mulsd   c2(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm4, %xmm14
    divsd   c6(%rip), %xmm14
    mulsd   %xmm9, %xmm14
    movapd  %xmm14, %xmm0
    movapd  %xmm5, %xmm14
    mulsd   c2(%rip), %xmm14
    movapd  %xmm6, %xmm15
    mulsd   c5(%rip), %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm7, %xmm14
    divsd   c6(%rip), %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm14, %xmm0
    movapd  %xmm6, %xmm14
    mulsd   c11(%rip), %xmm14
    movapd  %xmm7, %xmm15
    mulsd   c7(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm8, %xmm15
    mulsd   c2(%rip), %xmm15
    addsd   %xmm15, %xmm14
    divsd   c6(%rip), %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm0
    movapd  %xmm13, %xmm1
    /* flattening */
    movsd   one(%rip), %xmm14
    subsd   %xmm2, %xmm14
    mulsd   %xmm6, %xmm14
    mulsd   %xmm2, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm2, %xmm1
    addsd   %xmm14, %xmm1
    /* monotonicity */
    movapd  %xmm1, %xmm9
    subsd   %xmm6, %xmm9
    movapd  %xmm6, %xmm10
    subsd   %xmm0, %xmm10
    mulsd   %xmm10, %xmm9
    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm9
    ja      12f
    movapd  %xmm6, %xmm0
    movapd  %xmm6, %xmm1
12: ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .balign 16
absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
c2:      .double 2.0
c3:      .double 3.0
c4:      .double 4.0
c5:      .double 5.0
c6:      .double 6.0
c7:      .double 7.0
c11:     .double 11.0
c13_12:  .double 1.0833333333333333
c025:    .double 0.25
c01:     .double 0.1
c03:     .double 0.3
c06:     .double 0.6
half:    .double 0.5
one:     .double 1.0
eps36:   .double 1e-36
tiny99:  .double 1e-99
c085:    .double 0.85
c075:    .double 0.75
c05:     .double 0.5

    .section .note.GNU-stack,"",@progbits
