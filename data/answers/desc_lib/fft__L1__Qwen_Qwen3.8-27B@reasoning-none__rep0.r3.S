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
    movapd  %xmm3, %xmm4     # xmm4 = (x_re, x_im)
    shufpd  $1, %xmm3, %xmm4 # xmm4 = (x_im, x_re)
    movapd  %xmm2, %xmm5     # xmm5 = (w_re, w_im)
    shufpd  $1, %xmm2, %xmm5 # xmm5 = (w_im, w_re)

    # ac = x_re * w_re (low lane)
    movapd  %xmm4, %xmm6     # xmm6 = (x_im, x_re)
    andpd   %xmm2, %xmm6     # xmm6 = (0, x_re)
    andpd   %xmm5, %xmm6     # xmm6 = (0, x_re) * (w_im, w_re) = (0, x_re*w_re) = (0, ac)
    
    # Hmm, this is getting complicated. Let me use a different approach.
    # Let me reload and be more careful.

    # Actually, let me just do scalar-like operations more carefully.
    # I'll extract the low and high parts properly.

    # Start over with a cleaner approach for the multiply:
    # xmm3 = (x_re, x_im)
    # xmm2 = (w_re, w_im)

    # Get x_re in low: movlpd doesn't work, so use shufpd
    # x_re_low = low of xmm3
    # x_im_low = low of high of xmm3

    movapd  %xmm3, %xmm4
    shufpd  $0, %xmm3, %xmm4   # xmm4 = (x_re, x_re)  -- wrong, shufpd $0 selects low
    # Actually shufpd $0: result[0]=src1[0], result[1]=src0[1]
    # So shufpd $0, %xmm3, %xmm4 gives (x_re, x_im) -- same as xmm3
    # Let me think differently.

    # I'll just reload x and w and use scalar mulsd on the low parts after extraction.
    # To extract low double from xmm3: use shufpd to put it in both lanes, then use movsd
    # Or just use movsd from memory... but we already loaded.

    # Simplest: use shufpd to extract
    # x_re is in low 64 bits of xmm3
    # x_im is in high 64 bits of xmm3

    # xmm6 = x_re (in low), xmm7 = x_im (in low)
    movapd  %xmm3, %xmm6
    shufpd  $0, %xmm6, %xmm6   # No, shufpd $0: (src0[0], src1[1]) = (xmm6[0], xmm6[1]) = same
    # I'm confusing myself. Let me just do:
    # xmm6 gets x_re: shufpd with immediate to select low from xmm3 into both
    # Actually, the cleanest way in SSE2 is:
    #   movlpd is not an instruction. The correct extraction is via shufpd or via scalar loads.

    # Let me use a completely different strategy: just do 4 scalar multiplies.
    # Extract x_re: shufpd $0, %xmm3, %xmm6 gives (x3[0], x3[1]) -- no.
    # shufpd $0, %xmm3, %xmm6: result = (xmm3[0], xmm3[1]) -- same as xmm3.
    # shufpd $1, %xmm3, %xmm6: result = (xmm3[1], xmm3[1])
    # shufpd $2, %xmm3, %xmm6: result = (xmm3[0], xmm3[0])
    # shufpd $3, %xmm3, %xmm6: result = (xmm3[1], xmm3[0])

    # So: shufpd $2, %xmm3, %xmm6 -> (x_re, x_re)
    #     shufpd $1, %xmm3, %xmm7 -> (x_im, x_im)
    #     shufpd $2, %xmm2, %xmm8 -> (w_re, w_re)
    #     shufpd $1, %xmm2, %xmm9 -> (w_im, w_im)

    movapd  %xmm3, %xmm6
    shufpd  $2, %xmm3, %xmm6   # xmm6 = (x_re, x_re)
    movapd  %xmm3, %xmm7
    shufpd  $1, %xmm3, %xmm7   # xmm7 = (x_im, x_im)
    movapd  %xmm2, %xmm8
    shufpd  $2, %xmm2, %xmm8   # xmm8 = (w_re, w_re)
    movapd  %xmm2, %xmm9
    shufpd  $1, %xmm2, %xmm9   # xmm9 = (w_im, w_im)

    # Now:
    # ac = xmm6 * xmm8 (low lane is x_re*w_re)
    # bd = xmm7 * xmm9 (low lane is x_im*w_im)
    # ad = xmm6 * xmm9 (low lane is x_re*w_im)
    # bc = xmm7 * xmm8 (low lane is x_im*w_re)

    mulpd   %xmm8, %xmm6       # xmm6 = (ac, ac)
    mulpd   %xmm9, %xmm7       # xmm7 = (bd, bd)
    mulpd   %xmm9, %xmm8       # xmm8 = (ad, ad)
    mulpd   %xmm8, %xmm9       # Wait, I overwrote xmm8. Let me redo.

    # Let me be more careful with register usage.
    movapd  %xmm3, %xmm4       # save x
    movapd  %xmm2, %xmm5       # save w

    movapd  %xmm4, %xmm6
    shufpd  $2, %xmm4, %xmm6   # xmm6 = (x_re, x_re)
    movapd  %xmm4, %xmm7
    shufpd  $1, %xmm4, %xmm7   # xmm7 = (x_im, x_im)
    movapd  %xmm5, %xmm8
    shufpd  $2, %xmm5, %xmm8   # xmm8 = (w_re, w_re)
    movapd  %xmm5, %xmm9
    shufpd  $1, %xmm5, %xmm9   # xmm9 = (w_im, w_im)

    # ac
    mulpd   %xmm8, %xmm6       # xmm6 = (ac, ac)
    # bd
    mulpd   %xmm9, %xmm7       # xmm7 = (bd, bd)
    # ad: x_re * w_im
    movapd  %xmm4, %xmm10
    shufpd  $2, %xmm4, %xmm10  # xmm10 = (x_re, x_re)
    mulpd   %xmm9, %xmm10      # xmm10 = (ad, ad)
    # bc: x_im * w_re
    movapd  %xmm4, %xmm11
    shufpd  $1, %xmm4, %xmm11  # xmm11 = (x_im, x_im)
    mulpd   %xmm8, %xmm11      # xmm11 = (bc, bc)

    # real = ac - bd
    movapd  %xmm6, %xmm4       # reuse xmm4
    subsd   %xmm7, %xmm4       # xmm4 low = ac - bd
    # imag = ad + bc
    movapd  %xmm10, %xmm5      # reuse xmm5
    addsd   %xmm11, %xmm5      # xmm5 low = ad + bc

    # Now xmm4 low = real, xmm5 low = imag
    # Pack into xmm12: (real, imag)
    movapd  %xmm4, %xmm12
    movhpd  %xmm5, %xmm12      # xmm12 = (real, imag)

    addpd   %xmm12, %xmm0      # accumulate

    incq    %r11
    cmpq    %r12, %r11
    jl      .L_inner

    leaq    (%r15, %rbx, 8), %rdx
    movapd  %xmm0, (%rdx)

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .L_outer

.L_done:
    addq    $40, %rsp
    ret

.L_n1:
    movapd  (%r14), %xmm0
    movapd  %xmm0, (%r15)
    jmp     .L_done

    .size   fft, .-fft
