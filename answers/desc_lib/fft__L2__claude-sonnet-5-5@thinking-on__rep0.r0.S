    .text
    .globl fft
    .type fft, @function
fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # bit-reversal copy x -> y
    bsfq    %rdi, %r8            # log2(n)
    xorq    %r9, %r9             # j
.Lbr:
    cmpq    %rdi, %r9
    jge     .Lbr_done
    movq    %r9, %r10
    xorq    %r11, %r11
    movq    %r8, %rax
    testq   %rax, %rax
    jz      .Lstore
.Lbit:
    movq    %r10, %rbx
    andl    $1, %ebx
    shlq    $1, %r11
    orq     %rbx, %r11
    shrq    $1, %r10
    decq    %rax
    jnz     .Lbit
.Lstore:
    movq    %r9, %r12
    shlq    $4, %r12
    shlq    $4, %r11
    movupd  (%rdx,%r12), %xmm0
    movupd  %xmm0, (%rcx,%r11)
    incq    %r9
    jmp     .Lbr
.Lbr_done:

    movq    %rdi, %r14
    shlq    $4, %r14
    addq    %rcx, %r14           # end pointer of y
    movq    $2, %r8              # len
    movq    %rdi, %r13
    shlq    $3, %r13             # twiddle byte stride
.Lstage:
    cmpq    %rdi, %r8
    jg      .Ldone
    movq    %r8, %r9
    shrq    $1, %r9              # half
    movq    %r9, %r15
    shlq    $4, %r15             # half in bytes
    movq    %rcx, %r12           # block pointer
.Lblock:
    xorq    %rdx, %rdx           # twiddle byte offset
    xorq    %rax, %rax           # k
.Lk:
    movupd  (%rsi,%rdx), %xmm0
    movupd  (%r12), %xmm1
    movupd  (%r12,%r15), %xmm2
    movapd  %xmm0, %xmm5
    shufpd  $1, %xmm5, %xmm5     # (wi, wr)
    movapd  %xmm2, %xmm3
    unpcklpd %xmm3, %xmm3        # (a,a)
    unpckhpd %xmm2, %xmm2        # (b,b)
    mulpd   %xmm0, %xmm3         # (a wr, a wi)
    mulpd   %xmm5, %xmm2         # (b wi, b wr)
    addsubpd %xmm2, %xmm3        # (a wr - b wi, a wi + b wr)
    movapd  %xmm1, %xmm6
    addpd   %xmm3, %xmm1
    subpd   %xmm3, %xmm6
    movupd  %xmm1, (%r12)
    movupd  %xmm6, (%r12,%r15)
    addq    $16, %r12
    addq    %r13, %rdx
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lk
    addq    %r15, %r12           # move to next block
    cmpq    %r14, %r12
    jb      .Lblock
    shlq    $1, %r8
    shrq    $1, %r13
    jmp     .Lstage
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
