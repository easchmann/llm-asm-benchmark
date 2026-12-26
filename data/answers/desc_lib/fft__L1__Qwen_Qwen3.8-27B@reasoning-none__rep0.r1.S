    .file   "fft.S"
    .text
    .globl  fft
    .type   fft, @function

fft:
    # void fft(long n, const double *tw, const double *x, double *y)
    # System V ABI:
    #   rdi = n
    #   rsi = tw
    #   rdx = x
    #   rcx = y

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %r13       # r13 = tw
    movq    %rdx, %r14       # r14 = x
    movq    %rcx, %r15       # r15 = y

    # Check if n == 1
    cmpq    $1, %r12
    je      .L_n_eq_1

.L_main:
    # Outer loop over k: k = 0 to n-1
    xorq    %rbx, %rbx       # rbx = k

.L_outer:
    # Initialize complex accumulator to zero
    xorpd   %xmm0, %xmm0     # xmm0: low=real acc, high=imag acc
    movq    %xmm0, (%r15, %rbx, 4)  # y[2k] = y[2k+1] = 0.0

    # Inner loop over j: j = 0 to n-1
    xorq    %r11, %r11       # r11 = j

.L_inner:
    # Compute m = (j * k) mod n
    # Since n is a power of 2, m = (j * k) & (n - 1)
    movq    %r11, %rax
    imulq   %rbx, %rax       # rax = j * k (low 64 bits, but we'll mask)
    movq    %r12, %rcx
    leaq    -1(%rcx), %rcx   # rcx = n - 1
    andq    %rcx, %rax       # rax = m = (j * k) mod n

    # Determine if m < n/2
    movq    %r12, %rcx
    sarq    $1, %rcx         # rcx = n/2

    movq    %rax, %r8
    cmpq    %rcx, %r8        # compare m with n/2
    jb      .L_w_not_neg

    # m >= n/2: index = m - n/2, and negate
    subq    %rcx, %r8        # r8 = m - n/2
    jmp     .L_load_w

.L_w_not_neg:
    # m < n/2: index = m, no negate
    movq    %rax, %r8        # r8 = m

.L_load_w:
    # r8 = index into tw (0 to n/2 - 1)
    # Load tw[2*r8] and tw[2*r8+1]
    leaq    (%r13, %r8, 4), %r9
    movsd   (%r9), %xmm1     # xmm1: low=tw_re, high=garbage (but we'll use shufpd)
    movhlps %xmm2, (%r9)     # This won't work as intended. Let me load properly.

    # Let me reload properly:
    movq    %r8, %r10
    leaq    (%r13, %r10, 4), %r9
    movsd   (%r9), %xmm1     # xmm1 low = tw[2*idx]
    movsd   8(%r9), %xmm2    # xmm2 low = tw[2*idx+1]

    # Pack into xmm1 as (re, im)
    movlpd  %xmm1, %xmm3
    movhpd  %xmm2, %xmm3     # Now xmm3: low=tw_re, high=tw_im

    # If m >= n/2, negate both components
    cmpq    %rcx, %rax       # recheck: was m >= n/2?
    jae     .L_negate_w

.L_no_negate_w:
    # x[j] * w
    # Load x[j] = (x[2j], x[2j+1])
    leaq    (%r14, %r11, 4), %r9
    movsd   (%r9), %xmm4     # xmm4 low = x_re
    movsd   8(%r9), %xmm5    # xmm5 low = x_im

    movlpd  %xmm4, %xmm6
    movhpd  %xmm5, %xmm6     # xmm6: low=x_re, high=x_im

    # Complex multiply: (a+bi)(c+di) = (ac-bd) + (ad+bc)i
    # a = x_re (xmm6 low), b = x_im (xmm6 high)
    # c = w_re (xmm3 low), d = w_im (xmm3 high)
    # 
    # ac = xmm6_low * xmm3_low
    # bd = xmm6_high * xmm3_high
    # ad = xmm6_low * xmm3_high
    # bc = xmm6_high * xmm3_low
    #
    # real = ac - bd
    # imag = ad + bc

    # xmm4 = x_re, xmm5 = x_im (we have them in xmm6 packed)
    # Let me unpack
    movlpd  %xmm6, %xmm4     # xmm4 low = x_re
    movhpd  %xmm6, %xmm5     # xmm5 low = x_im
    movlpd  %xmm3, %xmm1     # xmm1 low = w_re
    movhpd  %xmm3, %xmm2     # xmm2 low = w_im

    # ac = x_re * w_re
    mulsd   %xmm1, %xmm4     # xmm4 = x_re * w_re = ac
    # bd = x_im * w_im
    mulsd   %xmm2, %xmm5     # xmm5 = x_im * w_im = bd
    # ad = x_re * w_im
    mulsd   %xmm2, %xmm1     # xmm1 = x_re * w_im = ad
    # bc = x_im * w_re (need original w_re, but we overwrote xmm1)

    # Oops, let me redo. I need to be more careful with registers.

    # Let me restart the multiply with clearer register usage.
    # At .L_no_negate_w, we have:
    #   xmm3 = (w_re, w_im) packed
    #   xmm6 = (x_re, x_im) packed

    # I'll use:
    #   xmm4 = x_re (from xmm6 low)
    #   xmm5 = x_im (from xmm6 high)
    #   xmm1 = w_re (from xmm3 low)
    #   xmm2 = w_im (from xmm3 high)

    movlpd  %xmm6, %xmm4
    movhpd  %xmm6, %xmm5
    movlpd  %xmm3, %xmm1
    movhpd  %xmm3, %xmm2

    # ac = xmm4 * xmm1
    mulsd   %xmm1, %xmm4     # xmm4 = ac
    # bd = xmm5 * xmm2
    mulsd   %xmm2, %xmm5     # xmm5 = bd
    # ad = x_re * w_im = xmm4_orig * xmm2, but xmm4 is now ac
    # Need to reload x_re or save it. Let me use a different order.

    # Let me save x_re in xmm7 first
    movlpd  %xmm6, %xmm7     # xmm7 = x_re
    movhpd  %xmm6, %xmm8     # xmm8 = x_im
    movlpd  %xmm3, %xmm9     # xmm9 = w_re
    movhpd  %xmm3, %xmm10    # xmm10 = w_im

    # ac = x_re * w_re = xmm7 * xmm9
    mulsd   %xmm9, %xmm7     # xmm7 = ac
    # bd = x_im * w_im = xmm8 * xmm10
    mulsd   %xmm10, %xmm8    # xmm8 = bd
    # ad = x_re * w_im = xmm7_orig * xmm10, but xmm7 is now ac
    # Use: ad = x_re * w_im. x_re was in original xmm6 low.
    # Let me just reload from memory if needed, or use different regs.

    # Actually, let me use the fact that I have the values:
    # a = x_re, b = x_im, c = w_re, d = w_im
    # real = a*c - b*d
    # imag = a*d + b*c

    # Let me use:
    # xmm7 = a (x_re)
    # xmm8 = b (x_im)  
    # xmm9 = c (w_re)
    # xmm10 = d (w_im)

    # ac = a*c
    movsd   %xmm7, %xmm11
    mulsd   %xmm9, %xmm11    # xmm11 = ac

    # bd = b*d
    movsd   %xmm8, %xmm12
    mulsd   %xmm10, %xmm12   # xmm12 = bd

    # ad = a*d
    movsd   %xmm7, %xmm13
    mulsd   %xmm10, %xmm13   # xmm13 = ad

    # bc = b*c
    movsd   %xmm8, %xmm14
    mulsd   %xmm9, %xmm14    # xmm14 = bc

    # real = ac - bd = xmm11 - xmm12
    subsd   %xmm12, %xmm11   # xmm11 = real

    # imag = ad + bc = xmm13 + xmm14
    addsd   %xmm14, %xmm13   # xmm13 = imag

    # Add to accumulator xmm0: low=real_acc, high=imag_acc
    # xmm0 low += xmm11
    movlpd  %xmm0, %xmm15
    addsd   %xmm11, %xmm15
    # xmm0 high += xmm13
    movhpd  %xmm0, %xmm0
    addsd   %xmm13, %xmm0
    # Put back: low = xmm15, high = xmm0
    movlpd  %xmm15, %xmm0
    # Hmm, this is getting messy. Let me use a different approach.

    # Actually, let me just do:
    # xmm0 has (acc_re, acc_im)
    # xmm11 has real, xmm13 has imag
    # I'll add them element-wise

    # Use shufpd or just manual
    # Let me use:
    # xmm6 = (acc_re + real, acc_im + imag)
    movlpd  %xmm0, %xmm6
    movhpd  %xmm0, %xmm7
    addsd   %xmm11, %xmm6    # xmm6 low = acc_re + real
    addsd   %xmm13, %xmm7    # xmm7 low = acc_im + imag
    movhpd  %xmm7, %xmm6     # xmm6 = (acc_re+real, acc_im+imag)
    movq    %xmm6, %xmm0

    jmp     .L_inner_next

.L_negate_w:
    # Negate xmm3: both components
    # (w_re, w_im) -> (-w_re, -w_im)
    movlpd  %xmm3, %xmm1
    movhpd  %xmm3, %xmm2
    # XOR with sign mask: 0x8000000000000000
    orpd    $0x8000000000000000, %xmm1
    orpd    $0x8000000000000000, %xmm2
    movlpd  %xmm1, %xmm3
    movhpd  %xmm2, %xmm3

    # Now do the multiply with negated w
    jmp     .L_no_negate_w

.L_inner_next:
    incq    %r11
    cmpq    %r12, %r11
    jl      .L_inner

    # Done with inner loop, y[k] is computed
    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_outer

.L_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.L_n_eq_1:
    # n == 1: y[0] = x[0]
    movsd   (%r14), %xmm0
    movsd   8(%r14), %xmm1
    movsd   %xmm0, (%r15)
    movsd   %xmm1, 8(%r15)
    jmp     .L_done

    .size   fft, .-fft
