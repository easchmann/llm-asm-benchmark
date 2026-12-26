    .text
    .globl spark_faceflux
    .type spark_faceflux,@function

# Stack frame (offsets from rsp after prologue):
#   0   Rprev[7]  left state of current face (right-face state of cell f-1)
#   64  Lcur[7]   right state of current face (left-face state of cell f)
#   128 Rnext[7]  right-face state of cell f
#   192 tiny, 200 smalldens, 208 smallpres, 216 cvisc
#   224 UL[5], 264 FL[5], 304 UR[5], 344 FR[5]
#   384 SLl, 392 SRl, 400 SLr, 408 SRr
# r10 = pointer to cell f-1 in q, r11 = pointer to flux of face f,
# rbx = f, r12 = n, r14 = shock, rbp = hybrid

.macro FLOORS a, b
    movsd 200(%rsp), %xmm0
    movsd 208(%rsp), %xmm2
    movsd \a(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, \a(%rsp)
    movsd \a+32(%rsp), %xmm1
    maxsd %xmm2, %xmm1
    movsd %xmm1, \a+32(%rsp)
    movsd \b(%rsp), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, \b(%rsp)
    movsd \b+32(%rsp), %xmm1
    maxsd %xmm2, %xmm1
    movsd %xmm1, \b+32(%rsp)
.endm

.macro CHECKZ off
    movsd \off(%rsp), %xmm0
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe 1f
    movsd 192(%rsp), %xmm1
    ucomisd %xmm1, %xmm0
    jb zeroflux
1:
.endm

.macro SIDE src, U, F, rm, rp
    movsd \src(%rsp), %xmm0
    movsd \src+8(%rsp), %xmm1
    movsd \src+16(%rsp), %xmm2
    movsd \src+24(%rsp), %xmm3
    movsd \src+32(%rsp), %xmm4
    movsd \src+40(%rsp), %xmm5
    movsd \src+48(%rsp), %xmm6
    movapd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movapd %xmm1, %xmm12
    subsd %xmm7, %xmm12
    movsd %xmm12, \rm(%rsp)
    movapd %xmm1, %xmm12
    addsd %xmm7, %xmm12
    movsd %xmm12, \rp(%rsp)
    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd half(%rip), %xmm9
    mulsd %xmm0, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm0, \U(%rsp)
    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, \U+8(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, \U+16(%rsp)
    movapd %xmm0, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm11, \U+24(%rsp)
    movsd %xmm8, \U+32(%rsp)
    movsd %xmm9, \F(%rsp)
    movapd %xmm9, %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, \F+8(%rsp)
    movapd %xmm9, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm12, \F+16(%rsp)
    movapd %xmm9, %xmm12
    mulsd %xmm3, %xmm12
    movsd %xmm12, \F+24(%rsp)
    addsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    movsd %xmm8, \F+32(%rsp)
.endm

.macro FLX U, F, k
    subsd \U+\k(%rsp), %xmm5
    mulsd %xmm13, %xmm5
    addsd \F+\k(%rsp), %xmm5
    movsd %xmm5, \k(%r11)
.endm

.macro STAR src, U, F
    movsd \src+8(%rsp), %xmm0
    movsd \src+32(%rsp), %xmm1
    movapd %xmm13, %xmm2
    subsd %xmm0, %xmm2
    movapd %xmm13, %xmm3
    subsd %xmm11, %xmm3
    divsd %xmm3, %xmm2
    movsd \U(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    movapd %xmm4, %xmm5
    FLX \U, \F, 0
    mulsd %xmm11, %xmm4
    movapd %xmm4, %xmm5
    FLX \U, \F, 8
    movsd \U+16(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    FLX \U, \F, 16
    movsd \U+24(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    FLX \U, \F, 24
    movapd %xmm10, %xmm5
    mulsd %xmm11, %xmm5
    movapd %xmm1, %xmm6
    mulsd %xmm0, %xmm6
    subsd %xmm6, %xmm5
    divsd %xmm3, %xmm5
    movsd \U+32(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    FLX \U, \F, 32
.endm

.macro COPYF off
    movsd \off(%rsp), %xmm0
    movsd %xmm0, (%r11)
    movsd \off+8(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd \off+16(%rsp), %xmm0
    movsd %xmm0, 16(%r11)
    movsd \off+24(%rsp), %xmm0
    movsd %xmm0, 24(%r11)
    movsd \off+32(%rsp), %xmm0
    movsd %xmm0, 32(%r11)
.endm

.macro CONS disp, d0, d1, d2, d3, d4
    movsd \disp(%r10), \d0
    movsd \disp+8(%r10), \d1
    movsd \disp+16(%r10), \d2
    movsd \disp+24(%r10), \d3
    movapd \d1, %xmm10
    mulsd %xmm10, %xmm10
    movapd \d2, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movapd \d3, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd \d0, %xmm10
    mulsd half(%rip), %xmm10
    addsd \disp+48(%r10), %xmm10
    movapd %xmm10, \d4
    mulsd \d0, \d1
    mulsd \d0, \d2
    mulsd \d0, \d3
.endm

.macro ADDV a, b, k
    subsd \b, \a
    mulsd %xmm13, \a
    movsd \k(%r11), %xmm10
    addsd \a, %xmm10
    movsd %xmm10, \k(%r11)
.endm

spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $432, %rsp
    movsd %xmm0, 192(%rsp)
    movsd %xmm1, 200(%rsp)
    movsd %xmm2, 208(%rsp)
    movsd %xmm3, 216(%rsp)
    mov %rdi, %r12
    mov %rdx, %r14
    mov %rcx, %rbp
    mov %r8, %r11
    lea 168(%rsi), %r10
    mov %r10, %rdi
    lea 0(%rsp), %rsi
    lea 64(%rsp), %rdx
    call recon
    FLOORS 0, 64
    xor %ebx, %ebx
.Lloop:
    lea 56(%r10), %rdi
    lea 128(%rsp), %rsi
    lea 64(%rsp), %rdx
    call recon
    FLOORS 128, 64
    CHECKZ 0
    CHECKZ 32
    CHECKZ 64
    CHECKZ 96
    SIDE 0, 224, 264, 384, 392
    SIDE 64, 304, 344, 400, 408
    movsd 384(%rsp), %xmm13
    minsd 400(%rsp), %xmm13
    movsd 392(%rsp), %xmm14
    maxsd 408(%rsp), %xmm14
    test %rbp, %rbp
    jz .Lhllc
    mov (%r14,%rbx,8), %rax
    or 8(%r14,%rbx,8), %rax
    jz .Lhllc
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm13
    ja .LcopyL
    ucomisd %xmm0, %xmm14
    jb .LcopyR
    movapd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movapd %xmm14, %xmm12
    subsd %xmm13, %xmm12
    xor %ecx, %ecx
.Lhll:
    movsd 264(%rsp,%rcx), %xmm0
    mulsd %xmm14, %xmm0
    movsd 344(%rsp,%rcx), %xmm1
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd 304(%rsp,%rcx), %xmm2
    subsd 224(%rsp,%rcx), %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, (%r11,%rcx)
    add $8, %rcx
    cmp $40, %rcx
    jb .Lhll
    jmp .Lvisc
.LcopyL:
    COPYF 264
    jmp .Lvisc
.LcopyR:
    COPYF 344
    jmp .Lvisc
.Lhllc:
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm13
    jae .LcopyL
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 64(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    movapd %xmm13, %xmm4
    subsd %xmm1, %xmm4
    movapd %xmm14, %xmm5
    subsd %xmm3, %xmm5
    movapd %xmm0, %xmm6
    mulsd %xmm4, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    mulsd %xmm3, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm1, %xmm0
    mulsd %xmm4, %xmm0
    subsd %xmm0, %xmm2
    addsd 32(%rsp), %xmm2
    subsd 96(%rsp), %xmm2
    movapd %xmm7, %xmm8
    subsd %xmm6, %xmm8
    divsd %xmm8, %xmm2
    movapd %xmm2, %xmm10
    subsd %xmm1, %xmm10
    mulsd %xmm6, %xmm10
    addsd 32(%rsp), %xmm10
    movapd %xmm2, %xmm11
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm11
    jae .LsideL
    ucomisd %xmm0, %xmm14
    jb .LcopyR
    movapd %xmm14, %xmm13
    STAR 64, 304, 344
    jmp .Lvisc
.LsideL:
    STAR 0, 224, 264
    jmp .Lvisc
zeroflux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11)
    movsd %xmm0, 8(%r11)
    movsd %xmm0, 16(%r11)
    movsd %xmm0, 24(%r11)
    movsd %xmm0, 32(%r11)
.Lvisc:
    movsd 8(%r10), %xmm13
    subsd 64(%r10), %xmm13
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm13
    mulsd 216(%rsp), %xmm13
    CONS 0, %xmm0, %xmm1, %xmm2, %xmm3, %xmm4
    CONS 56, %xmm5, %xmm6, %xmm7, %xmm8, %xmm9
    ADDV %xmm0, %xmm5, 0
    ADDV %xmm1, %xmm6, 8
    ADDV %xmm2, %xmm7, 16
    ADDV %xmm3, %xmm8, 24
    ADDV %xmm4, %xmm9, 32
    movups 128(%rsp), %xmm0
    movups %xmm0, 0(%rsp)
    movups 144(%rsp), %xmm0
    movups %xmm0, 16(%rsp)
    movups 160(%rsp), %xmm0
    movups %xmm0, 32(%rsp)
    movsd 176(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    add $56, %r10
    add $40, %r11
    inc %rbx
    cmp %rbx, %r12
    jge .Lloop
    add $432, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

# flat_one: rdi = pointer to cell j; returns coefficient in xmm0 (clobbers xmm1-7)
flat_one:
    movsd 88(%rdi), %xmm1
    subsd -24(%rdi), %xmm1
    andpd absmask(%rip), %xmm1
    movsd 144(%rdi), %xmm2
    subsd -80(%rdi), %xmm2
    andpd absmask(%rip), %xmm2
    maxsd tiny99(%rip), %xmm2
    movapd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd 40(%rdi), %xmm4
    mulsd 32(%rdi), %xmm4
    movapd %xmm1, %xmm5
    divsd %xmm4, %xmm5
    movsd one(%rip), %xmm0
    movsd 64(%rdi), %xmm6
    ucomisd -48(%rdi), %xmm6
    jae .Lfo_ret
    movsd c085(%rip), %xmm0
    subsd %xmm3, %xmm0
    movsd c085(%rip), %xmm7
    subsd c075(%rip), %xmm7
    divsd %xmm7, %xmm0
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm0
    minsd one(%rip), %xmm0
    movsd c075(%rip), %xmm1
    subsd %xmm5, %xmm1
    movsd c075(%rip), %xmm7
    subsd c025(%rip), %xmm7
    divsd %xmm7, %xmm1
    minsd one(%rip), %xmm1
    maxsd %xmm1, %xmm0
.Lfo_ret:
    ret

# flat: rdi = pointer to cell c; returns coefficient in xmm0 (clobbers xmm1-8)
flat:
    sub $56, %rdi
    call flat_one
    movapd %xmm0, %xmm8
    add $56, %rdi
    call flat_one
    minsd %xmm0, %xmm8
    add $56, %rdi
    call flat_one
    minsd %xmm8, %xmm0
    sub $56, %rdi
    ret

# recon: rdi = cell pointer, rsi = right-face out[7], rdx = left-face out[7]
recon:
    call flat
    movapd %xmm0, %xmm15
    movsd one(%rip), %xmm14
    subsd %xmm15, %xmm14
    xor %eax, %eax
.Lrloop:
    movsd -112(%rdi,%rax), %xmm0
    movsd -56(%rdi,%rax), %xmm1
    movsd (%rdi,%rax), %xmm2
    movsd 56(%rdi,%rax), %xmm3
    movsd 112(%rdi,%rax), %xmm4
    # b1
    movapd %xmm1, %xmm8
    addsd %xmm8, %xmm8
    movapd %xmm0, %xmm9
    subsd %xmm8, %xmm9
    addsd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    movapd %xmm1, %xmm8
    mulsd four(%rip), %xmm8
    movapd %xmm0, %xmm10
    subsd %xmm8, %xmm10
    movapd %xmm2, %xmm8
    mulsd three(%rip), %xmm8
    addsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    mulsd quarter(%rip), %xmm10
    mulsd k13(%rip), %xmm9
    addsd %xmm10, %xmm9
    movapd %xmm9, %xmm5
    # b2
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    movapd %xmm1, %xmm6
    subsd %xmm8, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd k13(%rip), %xmm6
    movapd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    mulsd quarter(%rip), %xmm8
    addsd %xmm8, %xmm6
    # b3
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    movapd %xmm2, %xmm7
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd k13(%rip), %xmm7
    movapd %xmm2, %xmm8
    mulsd three(%rip), %xmm8
    movapd %xmm3, %xmm10
    mulsd four(%rip), %xmm10
    subsd %xmm10, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd quarter(%rip), %xmm8
    addsd %xmm8, %xmm7
    # tau
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd absmask(%rip), %xmm8
    addsd eps36(%rip), %xmm5
    movapd %xmm8, %xmm9
    divsd %xmm5, %xmm9
    addsd one(%rip), %xmm9
    movapd %xmm9, %xmm5
    addsd eps36(%rip), %xmm6
    movapd %xmm8, %xmm9
    divsd %xmm6, %xmm9
    addsd one(%rip), %xmm9
    movapd %xmm9, %xmm6
    addsd eps36(%rip), %xmm7
    movapd %xmm8, %xmm9
    divsd %xmm7, %xmm9
    addsd one(%rip), %xmm9
    movapd %xmm9, %xmm7
    # right-face weights
    movapd %xmm5, %xmm9
    mulsd w01(%rip), %xmm9
    movapd %xmm6, %xmm10
    mulsd w06(%rip), %xmm10
    movapd %xmm7, %xmm11
    mulsd w03(%rip), %xmm11
    movapd %xmm0, %xmm12
    addsd %xmm12, %xmm12
    movapd %xmm1, %xmm13
    mulsd seven(%rip), %xmm13
    subsd %xmm13, %xmm12
    movapd %xmm2, %xmm13
    mulsd eleven(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd six(%rip), %xmm12
    mulsd %xmm9, %xmm12
    movapd %xmm2, %xmm13
    mulsd five(%rip), %xmm13
    subsd %xmm1, %xmm13
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm13
    divsd six(%rip), %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    movapd %xmm2, %xmm13
    addsd %xmm13, %xmm13
    movapd %xmm3, %xmm8
    mulsd five(%rip), %xmm8
    addsd %xmm8, %xmm13
    subsd %xmm4, %xmm13
    divsd six(%rip), %xmm13
    mulsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    divsd %xmm9, %xmm12
    mulsd %xmm15, %xmm12
    movapd %xmm2, %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm8, %xmm12
    # left-face weights (in place)
    mulsd w03(%rip), %xmm5
    mulsd w06(%rip), %xmm6
    mulsd w01(%rip), %xmm7
    movapd %xmm1, %xmm13
    mulsd five(%rip), %xmm13
    subsd %xmm0, %xmm13
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm13
    divsd six(%rip), %xmm13
    mulsd %xmm5, %xmm13
    movapd %xmm1, %xmm9
    addsd %xmm9, %xmm9
    movapd %xmm2, %xmm8
    mulsd five(%rip), %xmm8
    addsd %xmm8, %xmm9
    subsd %xmm3, %xmm9
    divsd six(%rip), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm13
    movapd %xmm2, %xmm9
    mulsd eleven(%rip), %xmm9
    movapd %xmm3, %xmm8
    mulsd seven(%rip), %xmm8
    subsd %xmm8, %xmm9
    movapd %xmm4, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm9
    divsd six(%rip), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm13
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    divsd %xmm5, %xmm13
    mulsd %xmm15, %xmm13
    movapd %xmm2, %xmm8
    mulsd %xmm14, %xmm8
    addsd %xmm8, %xmm13
    # monotonicity
    movapd %xmm12, %xmm8
    subsd %xmm2, %xmm8
    movapd %xmm2, %xmm9
    subsd %xmm13, %xmm9
    mulsd %xmm9, %xmm8
    xorpd %xmm9, %xmm9
    ucomisd %xmm9, %xmm8
    ja .Lrkeep
    movapd %xmm2, %xmm12
    movapd %xmm2, %xmm13
.Lrkeep:
    movsd %xmm12, (%rsi,%rax)
    movsd %xmm13, (%rdx,%rax)
    add $8, %rax
    cmp $56, %rax
    jb .Lrloop
    ret

    .section .rodata
    .balign 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .balign 8
one:    .double 1.0
half:   .double 0.5
quarter: .double 0.25
three:  .double 3.0
four:   .double 4.0
five:   .double 5.0
six:    .double 6.0
seven:  .double 7.0
eleven: .double 11.0
k13:    .double 1.08333333333333333333
eps36:  .double 1e-36
tiny99: .double 1e-99
c085:   .double 0.85
c075:   .double 0.75
c025:   .double 0.25
w01:    .double 0.1
w06:    .double 0.6
w03:    .double 0.3

    .section .note.GNU-stack,"",@progbits
