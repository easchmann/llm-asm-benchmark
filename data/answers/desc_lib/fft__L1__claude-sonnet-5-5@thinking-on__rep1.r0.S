    .text
    .globl fft
    .type fft, @function
fft:
    cmpq    $1, %rdi
    jne     .Lgen
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret
.Lgen:
    pushq   %rbx
    pushq   %r12
    movq    %rdi, %r8
    decq    %r8                 # mask = n-1
    movq    %rdi, %r9
    shrq    $1, %r9             # h = n/2
    movsd   .Lsign(%rip), %xmm6
    xorl    %r10d, %r10d        # k
.Lkloop:
    xorpd   %xmm0, %xmm0        # re acc
    xorpd   %xmm1, %xmm1        # im acc
    xorl    %eax, %eax          # m
    movq    %rdx, %r11          # x pointer
    xorl    %r12d, %r12d        # j
.Ljloop:
    movq    %rax, %rbx
    cmpq    %r9, %rbx
    jb      .Lpos
    subq    %r9, %rbx
    shlq    $4, %rbx
    movsd   (%rsi,%rbx), %xmm2
    movsd   8(%rsi,%rbx), %xmm3
    xorpd   %xmm6, %xmm2
    xorpd   %xmm6, %xmm3
    jmp     .Lhave
.Lpos:
    shlq    $4, %rbx
    movsd   (%rsi,%rbx), %xmm2
    movsd   8(%rsi,%rbx), %xmm3
.Lhave:
    movsd   (%r11), %xmm4       # a
    movsd   8(%r11), %xmm5      # b
    movapd  %xmm4, %xmm7
    mulsd   %xmm2, %xmm7        # a*c
    addsd   %xmm7, %xmm0
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        # b*d
    subsd   %xmm7, %xmm0
    mulsd   %xmm3, %xmm4        # a*d
    addsd   %xmm4, %xmm1
    mulsd   %xmm2, %xmm5        # b*c
    addsd   %xmm5, %xmm1
    addq    %r10, %rax
    andq    %r8, %rax
    addq    $16, %r11
    incq    %r12
    cmpq    %rdi, %r12
    jb      .Ljloop
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    addq    $16, %rcx
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lkloop
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft

    .section .rodata
    .align 8
.Lsign:
    .quad 0x8000000000000000
    .section .note.GNU-stack,"",@progbits
