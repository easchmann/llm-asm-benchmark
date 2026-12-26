    .file   "fft.S"
    .text
    .globl  fft
    .type   fft, @function

fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    pushq   %r9
    # Now stack is aligned to 16 bytes (8 pushes = 64 bytes from 16-aligned entry)

    movq    %rdi, %r12       # n
    movq    %rsi, %r13       # tw
    movq    %rdx, %r14       # x
    movq    %rcx, %r15       # y

    cmpq    $1, %r12
    je      .L_n1

.L_main:
    movq    %r12, %r10
    decq    %r10             # r10 = n-1
    movq    %r12, %r8
    shrq    $1, %r8          # r8 = n/2

    xorq    %rbx, %rbx       # k

.L_outer:
    xorpd   %xmm0, %xmm0     # accumulator: (0, 0)

    xorq    %r11, %r11       # j

.L_inner:
    # m = (j*k) & (n-1)
    movq    %r11, %rax
    imulq   %rbx, %rax
    andq    %r10, %rax       # m

    # Determine tw index and sign
    cmpq    %r8, %rax
    jb      .L_w_pos
    subq    %r8, %rax
    movq    $0x8000000000000000, %rcx   # sign mask (negative)
    jmp     .L_load_tw
.L_w_pos:
    xorq    %rcx, %rcx       # no sign change

.L_load_tw:
    # Load tw[rax]
    leaq    (%r13, %rax, 8), %rdx
    movapd  (%rdx), %xmm2    # xmm2 = (w_re, w_im)

    # Apply sign if needed
    testq   %rcx, %rcx
    jz      .L_sign_done
    movq    %rcx, %xmm3
    punpcklqdq %xmm3, %xmm3  # xmm3 = (sign, sign)
    xorpd   %xmm3, %xmm2
.L_sign_done:

    # Load x[j]
    leaq    (%r14, %r11, 8), %rdx
    movapd  (%rdx), %xmm3    # xmm3 = (x_re, x_im)

    # Complex multiply: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
    # a = x_re (low of xmm3), b = x_im (high of xmm3)
    # c = w_re (low of xmm2), d = w_im (high of xmm2)

    # Extract components using shufpd
    # xmm4 = (x_re, x_re) via shufpd $2
    # xmm5 = (x_im, x_im) via shufpd $1
    # xmm6 = (w_re, w_re) via shufpd $2
    # xmm7 = (w_im, w_im) via shufpd $1

    movapd  %xmm3, %xmm4
    shufpd  $2, %xmm4, %xmm4     # xmm4 = (x_re, x_re)
    movapd  %xmm3, %xmm5
    shufpd  $1, %xmm5, %xmm5     # xmm5 = (x_im, x_im)
    movapd  %xmm2, %xmm6
    shufpd  $2, %xmm6, %xmm6     # xmm6 = (w_re, w_re)
    movapd  %xmm2, %xmm7
    shufpd  $1, %xmm7, %xmm7     # xmm7 = (w_im, w_im)

    # ac = x_re * w_re
    movapd  %xmm4, %xmm8
    mulpd   %xmm6, %xmm8         # xmm8 = (ac, ac)

    # bd = x_im * w_im
    movapd  %xmm5, %xmm9
    mulpd   %xmm7, %xmm9         # xmm9 = (bd, bd)

    # ad = x_re * w_im
    movapd  %xmm4, %xmm10
    mulpd   %xmm7, %xmm10        # xmm10 = (ad, ad)

    # bc = x_im * w_re
    movapd  %xmm5, %xmm11
    mulpd   %xmm6, %xmm11        # xmm11 = (bc, bc)

    # real = ac - bd
    movapd  %xmm8, %xmm4
    subsd   %xmm9, %xmm4         # xmm4 low = ac - bd

    # imag = ad + bc
    movapd  %xmm10, %xmm5
    addsd   %xmm11, %xmm5        # xmm5 low = ad + bc

    # Pack into xmm6: (real, imag)
    # xmm4 low = real, xmm5 low = imag
    # We need (real, imag) in one xmm register.
    # Use movsd to build:
    #   xmm6 = 0
    #   movsd xmm4 into low of xmm6
    #   movsd xmm5 into high of xmm6

    xorpd   %xmm6, %xmm6
    movsd   %xmm4, %xmm6         # xmm6 low = real
    movsd   %xmm5, 8(%rsp)       # temp: store imag on stack
    movhpd  8(%rsp), %xmm6       # xmm6 = (real, imag)

    addpd   %xmm6, %xmm0         # accumulate

    incq    %r11
    cmpq    %r12, %r11
    jl      .L_inner

    # Store y[k]
    leaq    (%r15, %rbx, 8), %rdx
    movapd  %xmm0, (%rdx)

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_outer

.L_done:
    popq    %r9
    popq    %r8
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.L_n1:
    movapd  (%r14), %xmm0
    movapd  %xmm0, (%r15)
    jmp     .L_done

    .size   fft, .-fft
