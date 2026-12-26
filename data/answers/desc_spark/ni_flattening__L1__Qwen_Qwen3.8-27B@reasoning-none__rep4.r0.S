    .section .rodata
    .align 8
.Lmask_abs:
    .quad   0x7FFFFFFFFFFFFFFF
.Lconst_1:
    .quad   0x3FF0000000000000
.Lconst_0:
    .quad   0x0000000000000000
.Lconst_1e_99:
    .quad   0x231E02589A04390B
.Lconst_085:
    .quad   0x3FEB333333333333
.Lconst_010:
    .quad   0x3FC999999999999A
.Lconst_075:
    .quad   0x3FE8000000000000
.Lconst_050:
    .quad   0x3FE0000000000000

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14
    mov     %rsi, %r12
    mov     %rdx, %r13

    mov     %r14, %rcx
    xor     %rax, %rax

loop_start:
    test    %rcx, %rcx
    jle     loop_end

    imul    %rax, %rbx, 56

    movsd   (%r12, %rbx, 1, 144), %xmm0
    movsd   (%r12, %rbx, 1, 200), %xmm1
    movsd   (%r12, %rbx, 1, 88), %xmm2
    movsd   (%r12, %rbx, 1, 256), %xmm3
    movsd   (%r12, %rbx, 1, 32), %xmm4
    movsd   (%r12, %rbx, 1, 152), %xmm5
    movsd   (%r12, %rbx, 1, 120), %xmm6
    movsd   (%r12, %rbx, 1, 176), %xmm7

    movsd   %xmm1, %xmm8
    subsd   %xmm2, %xmm8
    andpd   .Lmask_abs(%rip), %xmm8

    movsd   %xmm3, %xmm9
    subsd   %xmm4, %xmm9
    andpd   .Lmask_abs(%rip), %xmm9

    movsd   .Lconst_1e_99(%rip), %xmm10
    maxsd   %xmm10, %xmm9
    divsd   %xmm9, %xmm8

    movsd   %xmm0, %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm1, %xmm10
    subsd   %xmm2, %xmm10
    andpd   .Lmask_abs(%rip), %xmm10
    divsd   %xmm9, %xmm10

    movsd   .Lconst_085(%rip), %xmm11
    subsd   %xmm8, %xmm11
    movsd   .Lconst_010(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   .Lconst_1(%rip), %xmm13
    minsd   %xmm13, %xmm11
    movsd   .Lconst_0(%rip), %xmm14
    maxsd   %xmm14, %xmm11

    movsd   .Lconst_1(%rip), %xmm15

    comisd  %xmm6, %xmm7
    jae     .Lskip_if

    movsd   .Lconst_075(%rip), %xmm15
    subsd   %xmm10, %xmm15
    movsd   .Lconst_050(%rip), %xmm14
    divsd   %xmm14, %xmm15
    movsd   .Lconst_1(%rip), %xmm12
    minsd   %xmm12, %xmm15
    maxsd   %xmm11, %xmm15
    movsd   %xmm15, %xmm15

.Lskip_if:
    movsd   .Lconst_1(%rip), %xmm12
    minsd   %xmm12, %xmm15
    movsd   %xmm15, (%r13, %rax, 8)

    inc     %rax
    dec     %rcx
    jmp     loop_start

loop_end:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size ni_flattening, .-ni_flattening
