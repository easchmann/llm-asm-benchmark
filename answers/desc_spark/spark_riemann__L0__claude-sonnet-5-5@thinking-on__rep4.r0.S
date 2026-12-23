    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack layout: UL=0, UR=40, FL=80, FR=120

.macro side P, U, F
    movsd   0(\P), %xmm9
    movsd   8(\P), %xmm10
    movsd   16(\P), %xmm11
    movsd   24(\P), %xmm12
    movsd   32(\P), %xmm13
    movapd  %xmm10, %xmm1
    mulsd   %xmm10, %xmm1
    movapd  %xmm11, %xmm2
    mulsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm12, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm9, %xmm2
    mulsd   %xmm15, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(\P), %xmm2
    movsd   %xmm9, \U+0(%rsp)
    movapd  %xmm9, %xmm3
    mulsd   %xmm10, %xmm3
    movsd   %xmm3, \U+8(%rsp)
    movsd   %xmm3, \F+0(%rsp)
    movapd  %xmm9, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, \U+16(%rsp)
    movapd  %xmm9, %xmm7
    mulsd   %xmm12, %xmm7
    movsd   %xmm7, \U+24(%rsp)
    movsd   %xmm2, \U+32(%rsp)
    movapd  %xmm3, %xmm7
    mulsd   %xmm10, %xmm7
    addsd   %xmm13, %xmm7
    movsd   %xmm7, \F+8(%rsp)
    movapd  %xmm3, %xmm7
    mulsd   %xmm11, %xmm7
    movsd   %xmm7, \F+16(%rsp)
    movapd  %xmm3, %xmm7
    mulsd   %xmm12, %xmm7
    movsd   %xmm7, \F+24(%rsp)
    movapd  %xmm2, %xmm7
    addsd   %xmm13, %xmm7
    mulsd   %xmm10, %xmm7
    movsd   %xmm7, \F+32(%rsp)
.endm

.macro copy5 off
    .irp i,0,8,16,24,32
    movsd   \off+\i(%rsp), %xmm1
    movsd   %xmm1, \i(%r9)
    .endr
.endm

spark_riemann:
    sub     $208, %rsp
    lea     1(%rdi), %rdi
    mov     %rdx, %r11
    lea     56(%rsi), %rax
    movsd   half(%rip), %xmm15
    xorpd   %xmm14, %xmm14
.Lloop:
    movsd   0(%r11), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lzero
    movsd   32(%r11), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lzero
    movsd   0(%rax), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lzero
    movsd   32(%rax), %xmm1
    ucomisd %xmm0, %xmm1
    jb      .Lzero

    movsd   40(%r11), %xmm2
    mulsd   32(%r11), %xmm2
    divsd   0(%r11), %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    divsd   0(%rax), %xmm3
    sqrtsd  %xmm3, %xmm3
    movsd   8(%r11), %xmm4
    movsd   8(%rax), %xmm5
    movapd  %xmm4, %xmm6
    subsd   %xmm2, %xmm6
    movapd  %xmm5, %xmm7
    subsd   %xmm3, %xmm7
    minsd   %xmm7, %xmm6
    movapd  %xmm4, %xmm8
    addsd   %xmm2, %xmm8
    movapd  %xmm5, %xmm9
    addsd   %xmm3, %xmm9
    maxsd   %xmm9, %xmm8

    side    %r11, 0, 80
    side    %rax, 40, 120

    test    %r8, %r8
    jz      .Lnonhyb
    cmpq    $0, (%rcx)
    jne     .Lhyb
    cmpq    $0, 8(%rcx)
    jne     .Lhyb
    jmp     .Lnonhyb

.Lhyb:
    ucomisd %xmm14, %xmm6
    ja      .Lcopyfl
    ucomisd %xmm14, %xmm8
    jb      .Lcopyfr
    movapd  %xmm8, %xmm7
    mulsd   %xmm6, %xmm7
    movapd  %xmm8, %xmm9
    subsd   %xmm6, %xmm9
    xor     %r10d, %r10d
.Lhll:
    movapd  %xmm8, %xmm1
    mulsd   80(%rsp,%r10), %xmm1
    movapd  %xmm6, %xmm2
    mulsd   120(%rsp,%r10), %xmm2
    subsd   %xmm2, %xmm1
    movsd   40(%rsp,%r10), %xmm3
    subsd   0(%rsp,%r10), %xmm3
    mulsd   %xmm7, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm9, %xmm1
    movsd   %xmm1, (%r9,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jne     .Lhll
    jmp     .Lnext

.Lnonhyb:
    ucomisd %xmm14, %xmm6
    jae     .Lcopyfl

    movsd   8(%r11), %xmm1
    movsd   8(%rax), %xmm2
    movapd  %xmm6, %xmm3
    subsd   %xmm1, %xmm3
    movapd  %xmm8, %xmm4
    subsd   %xmm2, %xmm4
    movsd   120(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    movsd   80(%rsp), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm5
    addsd   32(%r11), %xmm5
    subsd   32(%rax), %xmm5
    movsd   0(%rax), %xmm9
    mulsd   %xmm4, %xmm9
    movsd   0(%r11), %xmm10
    mulsd   %xmm3, %xmm10
    subsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm5

    movsd   0(%r11), %xmm10
    mulsd   %xmm3, %xmm10
    movapd  %xmm5, %xmm11
    subsd   %xmm1, %xmm11
    mulsd   %xmm11, %xmm10
    addsd   32(%r11), %xmm10

    ucomisd %xmm14, %xmm5
    jae     .Lleft
    ucomisd %xmm14, %xmm8
    jae     .Lright
    jmp     .Lcopyfr

.Lleft:
    movapd  %xmm6, %xmm7
    subsd   %xmm5, %xmm7
    mov     %r11, %rdx
    xor     %r10d, %r10d
    jmp     .Lcommon
.Lright:
    movapd  %xmm8, %xmm7
    subsd   %xmm5, %xmm7
    movapd  %xmm4, %xmm3
    movapd  %xmm8, %xmm6
    movapd  %xmm2, %xmm1
    mov     %rax, %rdx
    mov     $40, %r10d
    # ps must use right-state? spec: ps uses left state values (computed above)
.Lcommon:
    movsd   0(%rsp,%r10), %xmm9
    mulsd   %xmm3, %xmm9
    divsd   %xmm7, %xmm9
    movapd  %xmm9, %xmm11
    mulsd   %xmm5, %xmm11
    movsd   16(%rsp,%r10), %xmm12
    mulsd   %xmm3, %xmm12
    divsd   %xmm7, %xmm12
    movsd   24(%rsp,%r10), %xmm13
    mulsd   %xmm3, %xmm13
    divsd   %xmm7, %xmm13
    movsd   32(%rsp,%r10), %xmm2
    mulsd   %xmm3, %xmm2
    divsd   %xmm7, %xmm2
    movapd  %xmm10, %xmm4
    mulsd   %xmm5, %xmm4
    movsd   32(%rdx), %xmm3
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm4
    divsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm2

    subsd   0(%rsp,%r10), %xmm9
    mulsd   %xmm6, %xmm9
    addsd   80(%rsp,%r10), %xmm9
    movsd   %xmm9, 0(%r9)
    subsd   8(%rsp,%r10), %xmm11
    mulsd   %xmm6, %xmm11
    addsd   88(%rsp,%r10), %xmm11
    movsd   %xmm11, 8(%r9)
    subsd   16(%rsp,%r10), %xmm12
    mulsd   %xmm6, %xmm12
    addsd   96(%rsp,%r10), %xmm12
    movsd   %xmm12, 16(%r9)
    subsd   24(%rsp,%r10), %xmm13
    mulsd   %xmm6, %xmm13
    addsd   104(%rsp,%r10), %xmm13
    movsd   %xmm13, 24(%r9)
    subsd   32(%rsp,%r10), %xmm2
    mulsd   %xmm6, %xmm2
    addsd   112(%rsp,%r10), %xmm2
    movsd   %xmm2, 32(%r9)
    jmp     .Lnext

.Lcopyfl:
    copy5   80
    jmp     .Lnext
.Lcopyfr:
    copy5   120
    jmp     .Lnext
.Lzero:
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, 0(%r9)
    movsd   %xmm1, 8(%r9)
    movsd   %xmm1, 16(%r9)
    movsd   %xmm1, 24(%r9)
    movsd   %xmm1, 32(%r9)
.Lnext:
    add     $56, %r11
    add     $56, %rax
    add     $40, %r9
    add     $8, %rcx
    dec     %rdi
    jnz     .Lloop
    add     $208, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
