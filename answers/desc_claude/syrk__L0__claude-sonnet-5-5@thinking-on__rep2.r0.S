    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbx
    pushq   %r12
    movq    %rsi, %rbx
    shlq    $3, %rbx            # stride = m*8
    xorq    %r8, %r8            # i
    movq    %rdx, %r11          # row pointer of C
    movq    %rcx, %rax          # row pointer of A (row i)
.Louter:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorq    %r9, %r9
.Lscale:
    movsd   (%r11,%r9,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r11,%r9,8)
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lscale
    xorq    %r10, %r10          # k
.Lk:
    movsd   (%rax,%r10,8), %xmm3
    mulsd   %xmm0, %xmm3        # t = alpha*A[i][k]
    leaq    (%rcx,%r10,8), %r12 # &A[0][k]
    xorq    %r9, %r9
.Lj:
    movsd   (%r12), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%r11,%r9,8), %xmm4
    movsd   %xmm4, (%r11,%r9,8)
    addq    %rbx, %r12
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lk
    incq    %r8
    leaq    (%r11,%rdi,8), %r11
    addq    %rbx, %rax
    jmp     .Louter
.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
