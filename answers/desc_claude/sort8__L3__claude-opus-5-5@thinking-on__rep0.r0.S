    .text
    .globl sort8
    .type sort8, @function

# Compare-exchange: after this, \a <= \b (signed 64-bit). Uses %r12 as scratch.
.macro CS a, b
    movq    \a, %r12
    cmpq    \b, \a          # flags from a - b
    cmovg   \b, \a          # if a > b: a = b
    cmovg   %r12, \b        #           b = old a
.endm

# Arguments: n in %rdi, a in %rsi.
# Values: v0..v7 = r8, r9, r10, r11, rax, rcx, rdx, rbx.
sort8:
    pushq   %rbx
    pushq   %r12
    leaq    (%rsi,%rdi,8), %rdi     # end pointer
    cmpq    %rdi, %rsi
    jae     .Ldone
.Lloop:
    movq    0(%rsi),  %r8
    movq    8(%rsi),  %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %rax
    movq    40(%rsi), %rcx
    movq    48(%rsi), %rdx
    movq    56(%rsi), %rbx

    # layer 1: (0,2),(1,3),(4,6),(5,7)
    CS %r8,  %r10
    CS %r9,  %r11
    CS %rax, %rdx
    CS %rcx, %rbx
    # layer 2: (0,4),(1,5),(2,6),(3,7)
    CS %r8,  %rax
    CS %r9,  %rcx
    CS %r10, %rdx
    CS %r11, %rbx
    # layer 3: (0,1),(2,3),(4,5),(6,7)
    CS %r8,  %r9
    CS %r10, %r11
    CS %rax, %rcx
    CS %rdx, %rbx
    # layer 4: (2,4),(3,5)
    CS %r10, %rax
    CS %r11, %rcx
    # layer 5: (1,4),(3,6)
    CS %r9,  %rax
    CS %r11, %rdx
    # layer 6: (1,2),(3,4),(5,6)
    CS %r9,  %r10
    CS %r11, %rax
    CS %rcx, %rdx

    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %rax, 32(%rsi)
    movq    %rcx, 40(%rsi)
    movq    %rdx, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jb      .Lloop
.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
