    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

.macro CONS s, d
    movsd   (\s), %xmm0
    movsd   %xmm0, (\d)
    movsd   8(\s), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 8(\d)
    movsd   16(\s), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(\d)
    movsd   24(\s), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(\d)
    movsd   8(\s), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(\s), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(\s), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   HALF(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   48(\s), %xmm1
    movsd   %xmm1, 32(\d)
.endm

.macro PHYS s, u, f
    movsd   8(\s), %xmm0
    movsd   (\u), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (\f)
    movsd   8(\u), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(\s), %xmm1
    movsd   %xmm1, 8(\f)
    movsd   16(\u), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(\f)
    movsd   24(\u), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(\f)
    movsd   32(\u), %xmm1
    addsd   32(\s), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(\f)
.endm

ni_faceflux:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $584, %rsp
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15
    mov     %r8, %rbp
    movsd   %xmm0, 528(%rsp)
    movsd   %xmm1, 536(%rsp)
    movsd   %xmm2, 544(%rsp)
    movsd   %xmm3, 552(%rsp)
    mov     $-1, %rbx

.Lcell:
    imul    $56, %rbx, %rax
    lea     168(%r13,%rax), %rax
    # ---- flattening ----
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   ABSM(%rip), %xmm0
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   ABSM(%rip), %xmm1
    maxsd   E99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    movsd   C085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   P1(%rip), %xmm5
    minsd   ONE(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   ONE(%rip), %xmm14
    movsd   8(%rax), %xmm7
    ucomisd 64(%rax), %xmm7
    jbe     .Lnoflat
    movsd   C075(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   HALF(%rip), %xmm6
    minsd   ONE(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm14
.Lnoflat:
    minsd   ONE(%rip), %xmm14
    movsd   ONE(%rip), %xmm15
    subsd   %xmm14, %xmm15

    # ---- reconstruct ----
    xor     %ecx, %ecx
.Lrec:
    movsd   -112(%rax), %xmm0
    movsd   -56(%rax), %xmm1
    movsd   (%rax), %xmm2
    movsd   56(%rax), %xmm3
    movsd   112(%rax), %xmm4
    # b1
    movapd  %xmm1, %xmm5
    addsd   %xmm1, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   C1312(%rip), %xmm6
    movapd  %xmm1, %xmm5
    mulsd   FOUR(%rip), %xmm5
    movapd  %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    movapd  %xmm2, %xmm5
    mulsd   THREE(%rip), %xmm5
    addsd   %xmm5, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   QUARTER(%rip), %xmm7
    addsd   %xmm7, %xmm6
    # b2
    movapd  %xmm2, %xmm5
    addsd   %xmm2, %xmm5
    movapd  %xmm1, %xmm8
    subsd   %xmm5, %xmm8
    addsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   C1312(%rip), %xmm8
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   QUARTER(%rip), %xmm7
    addsd   %xmm7, %xmm8
    # b3
    movapd  %xmm3, %xmm5
    addsd   %xmm3, %xmm5
    movapd  %xmm2, %xmm9
    subsd   %xmm5, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   C1312(%rip), %xmm9
    movapd  %xmm2, %xmm7
    mulsd   THREE(%rip), %xmm7
    movapd  %xmm3, %xmm5
    mulsd   FOUR(%rip), %xmm5
    subsd   %xmm5, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   QUARTER(%rip), %xmm7
    addsd   %xmm7, %xmm9
    # tau
    movapd  %xmm6, %xmm10
    subsd   %xmm9, %xmm10
    andpd   ABSM(%rip), %xmm10
    movsd   E36(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movapd  %xmm10, %xmm7
    divsd   %xmm6, %xmm7
    addsd   ONE(%rip), %xmm7
    addsd   %xmm5, %xmm8
    movapd  %xmm10, %xmm11
    divsd   %xmm8, %xmm11
    addsd   ONE(%rip), %xmm11
    addsd   %xmm5, %xmm9
    movapd  %xmm10, %xmm12
    divsd   %xmm9, %xmm12
    addsd   ONE(%rip), %xmm12
    # up weights
    movsd   P1(%rip), %xmm5
    mulsd   %xmm7, %xmm5
    movsd   P6(%rip), %xmm6
    mulsd   %xmm11, %xmm6
    movsd   P3(%rip), %xmm8
    mulsd   %xmm12, %xmm8
    movapd  %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm8, %xmm9
    divsd   %xmm9, %xmm5
    divsd   %xmm9, %xmm6
    divsd   %xmm9, %xmm8
    # cp1
    movapd  %xmm0, %xmm9
    addsd   %xmm0, %xmm9
    movapd  %xmm1, %xmm10
    mulsd   SEVEN(%rip), %xmm10
    subsd   %xmm10, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   ELEVEN(%rip), %xmm10
    addsd   %xmm10, %xmm9
    divsd   SIX(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    # cp2
    movapd  %xmm2, %xmm9
    mulsd   FIVE(%rip), %xmm9
    subsd   %xmm1, %xmm9
    movapd  %xmm3, %xmm10
    addsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    divsd   SIX(%rip), %xmm9
    mulsd   %xmm9, %xmm6
    # cp3
    movapd  %xmm2, %xmm9
    addsd   %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   FIVE(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm4, %xmm9
    divsd   SIX(%rip), %xmm9
    mulsd   %xmm9, %xmm8
    addsd   %xmm6, %xmm5
    addsd   %xmm8, %xmm5
    movapd  %xmm5, %xmm13
    # um weights
    movsd   P3(%rip), %xmm5
    mulsd   %xmm7, %xmm5
    movsd   P6(%rip), %xmm6
    mulsd   %xmm11, %xmm6
    movsd   P1(%rip), %xmm8
    mulsd   %xmm12, %xmm8
    movapd  %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm8, %xmm9
    divsd   %xmm9, %xmm5
    divsd   %xmm9, %xmm6
    divsd   %xmm9, %xmm8
    # cm1
    movapd  %xmm1, %xmm9
    mulsd   FIVE(%rip), %xmm9
    subsd   %xmm0, %xmm9
    movapd  %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    divsd   SIX(%rip), %xmm9
    mulsd   %xmm9, %xmm5
    # cm2
    movapd  %xmm1, %xmm9
    addsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   FIVE(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    divsd   SIX(%rip), %xmm9
    mulsd   %xmm9, %xmm6
    # cm3
    movapd  %xmm2, %xmm9
    mulsd   ELEVEN(%rip), %xmm9
    movapd  %xmm3, %xmm10
    mulsd   SEVEN(%rip), %xmm10
    subsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm10
    addsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    divsd   SIX(%rip), %xmm9
    mulsd   %xmm9, %xmm8
    addsd   %xmm6, %xmm5
    addsd   %xmm8, %xmm5
    # blend
    mulsd   %xmm14, %xmm5
    movapd  %xmm15, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm14, %xmm13
    addsd   %xmm6, %xmm13
    # monotonicity check
    movapd  %xmm13, %xmm7
    subsd   %xmm2, %xmm7
    movapd  %xmm2, %xmm8
    subsd   %xmm5, %xmm8
    mulsd   %xmm8, %xmm7
    xorpd   %xmm9, %xmm9
    ucomisd %xmm7, %xmm9
    jb      .Lkeep
    movapd  %xmm2, %xmm5
    movapd  %xmm2, %xmm13
.Lkeep:
    movsd   %xmm5, 64(%rsp,%rcx,8)
    movsd   %xmm13, 128(%rsp,%rcx,8)
    add     $8, %rax
    inc     %rcx
    cmp     $7, %rcx
    jne     .Lrec

    # clamps
    movsd   536(%rsp), %xmm0
    movapd  %xmm0, %xmm1
    maxsd   64(%rsp), %xmm1
    movsd   %xmm1, 64(%rsp)
    movapd  %xmm0, %xmm1
    maxsd   128(%rsp), %xmm1
    movsd   %xmm1, 128(%rsp)
    movsd   544(%rsp), %xmm0
    movapd  %xmm0, %xmm1
    maxsd   96(%rsp), %xmm1
    movsd   %xmm1, 96(%rsp)
    movapd  %xmm0, %xmm1
    maxsd   160(%rsp), %xmm1
    movsd   %xmm1, 160(%rsp)

    test    %rbx, %rbx
    js      .Lcopy

    lea     (%rbx,%rbx,4), %rdx
    lea     (%rbp,%rdx,8), %rdx
    xor     %ecx, %ecx
    test    %r15, %r15
    jz      .Lhlldone
    mov     (%r14,%rbx,8), %rax
    or      8(%r14,%rbx,8), %rax
    setnz   %cl
.Lhlldone:

    # ---- riemann ----
    lea     0(%rsp), %rsi
    lea     64(%rsp), %rdi
    movsd   (%rsi), %xmm0
    minsd   (%rdi), %xmm0
    minsd   32(%rsi), %xmm0
    minsd   32(%rdi), %xmm0
    movsd   528(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lnotiny
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)
    movsd   %xmm0, 8(%rdx)
    movsd   %xmm0, 16(%rdx)
    movsd   %xmm0, 24(%rdx)
    movsd   %xmm0, 32(%rdx)
    jmp     .Lvisc
.Lnotiny:
    movsd   40(%rsi), %xmm0
    mulsd   32(%rsi), %xmm0
    divsd   (%rsi), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   40(%rdi), %xmm1
    mulsd   32(%rdi), %xmm1
    divsd   (%rdi), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   8(%rsi), %xmm8
    subsd   %xmm0, %xmm8
    movsd   8(%rdi), %xmm2
    subsd   %xmm1, %xmm2
    minsd   %xmm2, %xmm8
    movsd   8(%rsi), %xmm9
    addsd   %xmm0, %xmm9
    movsd   8(%rdi), %xmm2
    addsd   %xmm1, %xmm2
    maxsd   %xmm2, %xmm9

    lea     192(%rsp), %r8
    lea     240(%rsp), %r9
    lea     288(%rsp), %r10
    lea     336(%rsp), %r11
    CONS    %rsi, %r8
    CONS    %rdi, %r9
    PHYS    %rsi, %r8, %r10
    PHYS    %rdi, %r9, %r11

    xorpd   %xmm7, %xmm7
    test    %ecx, %ecx
    jz      .Lhllc
    # HLL
    ucomisd %xmm7, %xmm8
    ja      .LuseL
    ucomisd %xmm9, %xmm7
    ja      .LuseR
    movapd  %xmm9, %xmm6
    mulsd   %xmm8, %xmm6
    movapd  %xmm9, %xmm5
    subsd   %xmm8, %xmm5
    xor     %eax, %eax
.Lhllloop:
    movsd   (%r10,%rax,8), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm8, %xmm1
    subsd   %xmm1, %xmm0
    movsd   (%r9,%rax,8), %xmm1
    subsd   (%r8,%rax,8), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %eax
    cmp     $5, %eax
    jne     .Lhllloop
    jmp     .Lvisc

.LuseL:
    movsd   (%r10), %xmm0
    movsd   %xmm0, (%rdx)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 8(%rdx)
    movsd   16(%r10), %xmm0
    movsd   %xmm0, 16(%rdx)
    movsd   24(%r10), %xmm0
    movsd   %xmm0, 24(%rdx)
    movsd   32(%r10), %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lvisc
.LuseR:
    movsd   (%r11), %xmm0
    movsd   %xmm0, (%rdx)
    movsd   8(%r11), %xmm0
    movsd   %xmm0, 8(%rdx)
    movsd   16(%r11), %xmm0
    movsd   %xmm0, 16(%rdx)
    movsd   24(%r11), %xmm0
    movsd   %xmm0, 24(%rdx)
    movsd   32(%r11), %xmm0
    movsd   %xmm0, 32(%rdx)
    jmp     .Lvisc

.Lhllc:
    ucomisd %xmm7, %xmm8
    jae     .LuseL
    ucomisd %xmm9, %xmm7
    ja      .LuseR
    movapd  %xmm8, %xmm0
    subsd   8(%rsi), %xmm0
    mulsd   (%rsi), %xmm0           # lm
    movapd  %xmm9, %xmm1
    subsd   8(%rdi), %xmm1
    mulsd   (%rdi), %xmm1           # rm
    movapd  %xmm1, %xmm2
    mulsd   8(%rdi), %xmm2
    movapd  %xmm0, %xmm3
    mulsd   8(%rsi), %xmm3
    subsd   %xmm3, %xmm2
    addsd   32(%rsi), %xmm2
    subsd   32(%rdi), %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    divsd   %xmm3, %xmm2            # contact
    movapd  %xmm2, %xmm3
    subsd   8(%rsi), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   32(%rsi), %xmm3         # pstar
    ucomisd %xmm7, %xmm2
    jae     .Lstarl
    mov     %rdi, %rsi
    mov     %r9, %r8
    mov     %r11, %r10
    movapd  %xmm9, %xmm4
    jmp     .Lstar
.Lstarl:
    movapd  %xmm8, %xmm4
.Lstar:
    movapd  %xmm4, %xmm5
    subsd   8(%rsi), %xmm5          # numer
    movapd  %xmm4, %xmm6
    subsd   %xmm2, %xmm6            # denom
    movsd   (%rsi), %xmm0
    mulsd   %xmm5, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 384(%rsp)
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 392(%rsp)
    movsd   16(%r8), %xmm0
    mulsd   %xmm5, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 400(%rsp)
    movsd   24(%r8), %xmm0
    mulsd   %xmm5, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 408(%rsp)
    movsd   32(%r8), %xmm0
    mulsd   %xmm5, %xmm0
    movapd  %xmm3, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   32(%rsi), %xmm1
    mulsd   8(%rsi), %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 416(%rsp)
    xor     %eax, %eax
.Lstarloop:
    movsd   384(%rsp,%rax,8), %xmm0
    subsd   (%r8,%rax,8), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%r10,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %eax
    cmp     $5, %eax
    jne     .Lstarloop

.Lvisc:
    movsd   552(%rsp), %xmm8
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm8
    jp      .Ldovisc
    je      .Lcopy
.Ldovisc:
    imul    $56, %rbx, %rax
    lea     168(%r13,%rax), %rdi
    lea     -56(%rdi), %rsi
    movsd   8(%rsi), %xmm0
    subsd   8(%rdi), %xmm0
    maxsd   %xmm7, %xmm0
    mulsd   %xmm0, %xmm8            # nu
    lea     432(%rsp), %r8
    lea     480(%rsp), %r9
    CONS    %rsi, %r8
    CONS    %rdi, %r9
    xor     %eax, %eax
.Lviscloop:
    movsd   (%r8,%rax,8), %xmm0
    subsd   (%r9,%rax,8), %xmm0
    mulsd   %xmm8, %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %eax
    cmp     $5, %eax
    jne     .Lviscloop

.Lcopy:
    movups  128(%rsp), %xmm0
    movups  %xmm0, 0(%rsp)
    movups  144(%rsp), %xmm0
    movups  %xmm0, 16(%rsp)
    movups  160(%rsp), %xmm0
    movups  %xmm0, 32(%rsp)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 48(%rsp)

    inc     %rbx
    cmp     %r12, %rbx
    jle     .Lcell

    add     $584, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
ABSM:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
ONE:     .quad 0x3FF0000000000000
HALF:    .quad 0x3FE0000000000000
QUARTER: .quad 0x3FD0000000000000
C085:    .quad 0x3FEB333333333333
C075:    .quad 0x3FE8000000000000
P1:      .quad 0x3FB999999999999A
P3:      .quad 0x3FD3333333333333
P6:      .quad 0x3FE3333333333333
C1312:   .quad 0x3FF1555555555555
THREE:   .double 3.0
FOUR:    .double 4.0
FIVE:    .double 5.0
SIX:     .double 6.0
SEVEN:   .double 7.0
ELEVEN:  .double 11.0
E99:     .double 1e-99
E36:     .double 1e-36

    .section .note.GNU-stack,"",@progbits
