    .text
    .globl fft
fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # tw
    movq    %rdx, %r13      # x
    movq    %rcx, %r14      # y

    cmpq    $1, %rbx
    je      .Lexit

    # n >= 2: O(n^2) DFT
    movq    $0, %r15        # k = 0
.Lk_loop:
    cmpq    %rbx, %r15
    jge     .Lexit

    xorpd   %xmm0, %xmm0    # acc = (0,0)
    movq    $0, %r11        # j = 0
.Lj_loop:
    cmpq    %rbx, %r11
    jge     .Lj_done

    # r = (j*k) % n
    movq    %r11, %rax
    mulq    %r15
    movq    %rbx, %r9
    divq    %r9
    movq    %rdx, %r10      # r

    # half_n
    movq    %rbx, %r8
    sarq    $1, %r8

    cmpq    %r8, %r10
    je      .Lw_half
    jb      .Lw_small
    jmp     .Lw_large

.Lw_small:
    movq    %r12, %r9
    leaq    0(%r9,%r10,16), %r9
    movsd   0(%r9), %xmm2
    movsd   8(%r9), %xmm3
    jmp     .Ldo_mult

.Lw_half:
    # w = (-1.0, 0.0)
    # Load -1.0
    subpd   %xmm3, %xmm3    # 0 - 0 = 0 (xmm3 is already 0 from before? No, it's undefined)
    # Let me just define constants properly
    # I'll use a different approach: construct -1 and 0
    # For -1.0: 0xBFF0000000000000
    movabs  $0xBFF0000000000000, %rax
    movq    %rax, %xmm2
    xorpd   %xmm3, %xmm3
    jmp     .Ldo_mult

.Lw_large:
    subq    %r8, %r10
    movq    %r12, %r9
    leaq    0(%r9,%r10,16), %r9
    movsd   0(%r9), %xmm2
    movsd   8(%r9), %xmm3
    # Negate: flip sign bits
    movabs  $0x8000000000000000, %rax
    movq    %rax, %xmm1
    xorpd   %xmm1, %xmm2
    xorpd   %xmm1, %xmm3
    jmp     .Ldo_mult

.Ldo_mult:
    # xmm2 = w_re, xmm3 = w_im
    # Load x[j]
    movq    %r13, %r9
    leaq    0(%r9,%r11,16), %r9
    movsd   0(%r9), %xmm4    # x_re
    movsd   8(%r9), %xmm5    # x_im

    # Complex mult: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
    # a=xmm4, b=xmm5, c=xmm2, d=xmm3
    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6     # a*c
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7     # b*d
    subsd   %xmm7, %xmm6     # ac-bd = result_re

    movsd   %xmm4, %xmm7
    mulsd   %xmm3, %xmm7     # a*d
    movsd   %xmm5, %xmm1
    mulsd   %xmm2, %xmm1     # b*c
    addsd   %xmm1, %xmm7     # ad+bc = result_im

    # Add to acc (xmm0)
    movlpd  %xmm0, %xmm8
    addsd   %xmm6, %xmm8
    movlpd  %xmm8, %xmm0

    movhpd  %xmm0, %xmm8
    addsd   %xmm7, %xmm8
    movhpd  %xmm8, %xmm0

    jmp     .Lj_next

.Lj_done:
    # Store y[k]
    movq    %r14, %r9
    leaq    0(%r9,%r15,16), %r9
    movq    %xmm0, 0(%r9)
    movhpd  %xmm0, %xmm1
    movsd   %xmm1, 8(%r9)

    jmp     .Lk_next

.Lj_next:
    incq    %r11
    jmp     .Lj_loop

.Lk_next:
    incq    %r15
    jmp     .Lk_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
