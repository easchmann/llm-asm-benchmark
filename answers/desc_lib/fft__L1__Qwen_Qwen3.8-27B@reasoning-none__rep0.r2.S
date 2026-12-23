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

    movq    %rdi, %r12       # n
    movq    %rsi, %r13       # tw
    movq    %rdx, %r14       # x
    movq    %rcx, %r15       # y

    cmpq    $1, %r12
    je      .L_n1

.L_main:
    movq    %r12, %r10
    decq    %r10             # r10 = n-1

    xorq    %rbx, %rbx       # k

.L_outer:
    xorpd   %xmm0, %xmm0     # acc

    xorq    %r11, %r11       # j

.L_inner:
    # m = (j*k) & (n-1)
    movq    %r11, %rax
    imulq   %rbx, %rax
    andq    %r10, %rax       # m

    # tw index and sign
    movq    %r12, %rcx
    shrq    $1, %rcx         # n/2

    movq    %rax, %r8
    cmpq    %rcx, %r8
    jb      .L_w_pos
    subq    %rcx, %r8
    movq    $0x8000000000000000, %r9
    jmp     .L_load_tw
.L_w_pos:
    xorq    %r9, %r9

.L_load_tw:
    # r8 = tw_idx, r9 = sign mask
    movq    %r8, %rdx
    leaq    (%r13, %rdx, 8), %rdx   # rdx = &tw[2*r8]
    movapd  (%rdx), %xmm2           # (w_re, w_im)

    testq   %r9, %r9
    jz      .L_w_ok
    movq    %r9, %xmm1
    punpcklqdq %xmm1, %xmm1
    xorpd   %xmm1, %xmm2
.L_w_ok:
    # xmm2 = (w_re, w_im)

    # Load x[j]
    leaq    (%r14, %r11, 8), %rdx
    movapd  (%rdx), %xmm3           # (x_re, x_im)

    # Complex multiply: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
    # a=x_re, b=x_im, c=w_re, d=w_im
    # Extract components
    movlpd  %xmm3, %xmm4     # x_re in xmm4 low
    movhpd  %xmm3, %xmm5     # x_im in xmm5 low
    movlpd  %xmm2, %xmm6     # w_re in xmm6 low
    movhpd  %xmm2, %xmm7     # w_im in xmm7 low

    # ac = x_re * w_re
    mulsd   %xmm6, %xmm4     # xmm4 = ac
    # bd = x_im * w_im
    mulsd   %xmm7, %xmm5     # xmm5 = bd
    # ad = x_re * w_im: need x_re again
    # x_re was in xmm3 low. Let me reload or use shufpd
    movlpd  %xmm3, %xmm8     # x_re again
    movsd   %xmm7, %xmm8     # xmm8 = ad = x_re * w_im
    # bc = x_im * w_re
    movhpd  %xmm3, %xmm9     # x_im
    mulsd   %xmm6, %xmm9     # xmm9 = bc

    # real = ac - bd
    subsd   %xmm5, %xmm4     # xmm4 = ac - bd = real
    # imag = ad + bc
    addsd   %xmm9, %xmm8     # xmm8 = ad + bc = imag

    # Add to accumulator xmm0 = (acc_re, acc_im)
    # xmm0 low += real (xmm4)
    # xmm0 high += imag (xmm8)
    # 
    # Let me pack real and imag into a temp xmm
    # Use shufpd to combine
    # xmm10 = (real, imag)
    movlpd  %xmm4, %xmm10
    movhpd  %xmm8, %xmm10    # xmm10 = (real, imag)

    # Add to accumulator
    addpd   %xmm10, %xmm0    # xmm0 += (real, imag)

    # j++
    incq    %r11
    cmpq    %r12, %r11
    jl      .L_inner

    # Store y[k]
    leaq    (%r15, %rbx, 8), %rdx
    movapd  %xmm0, (%rdx)

    # k++
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_outer

.L_done:
    addq    $40, %rsp
    ret

.L_n1:
    # y[0] = x[0]
    movapd  (%r14), %xmm0
    movapd  %xmm0, (%r15)
    jmp     .L_done

    .size   fft, .-fft
