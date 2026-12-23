    .text
    .globl sort8
    .type sort8,@function

# Compare-and-swap macro: ensures \a <= \b afterwards (both are 64-bit GP regs)
# Clobbers %rax and %rdx.
    .macro CAS a, b
    cmpq    \b, \a
    movq    \a, %rax
    cmovg   \b, %rax
    movq    \b, %rdx
    cmovg   \a, %rdx
    movq    %rax, \a
    movq    %rdx, \b
    .endm

# void sort8(long n, long *a)
# rdi = n, rsi = a
sort8:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rcx
    shr     $3, %rcx            # rcx = n / 8 = number of groups
    test    %rcx, %rcx
    jz      .Ldone

.Lloop:
    movq    0(%rsi),  %r8
    movq    8(%rsi),  %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    # 19-comparator optimal sorting network for 8 elements
    CAS     %r8,  %r9
    CAS     %r10, %r11
    CAS     %r12, %r13
    CAS     %r14, %r15

    CAS     %r8,  %r10
    CAS     %r9,  %r11
    CAS     %r12, %r14
    CAS     %r13, %r15

    CAS     %r9,  %r10
    CAS     %r13, %r14
    CAS     %r8,  %r12
    CAS     %r11, %r15

    CAS     %r9,  %r13
    CAS     %r10, %r14

    CAS     %r9,  %r12
    CAS     %r11, %r14

    CAS     %r10, %r12
    CAS     %r11, %r13

    CAS     %r11, %r12

    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size sort8, .-sort8
