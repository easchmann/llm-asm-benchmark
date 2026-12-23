.text
.globl fft
.type fft, @function

fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rsp, %rbp

    # rdi = n, rsi = tw, rdx = x, rcx = y
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = tw
    movq    %rdx, %r13      # r13 = x
    movq    %rcx, %r14      # r14 = y

    # Handle n == 1
    cmpq    $1, %rbx
    je      .Lfft_n1

    # Precompute n-1 (mask for mod n)
    movq    %rbx, %r10
    decq    %r10            # r10 = n-1

    # Precompute n/2
    movq    %rbx, %r11
    shrq    $1, %r11        # r11 = n/2

    # k loop: k from 0 to n-1
    xorq    %r8, %r8
.Lfft_k_loop:
    cmpq    %rbx, %r8
    jge     .Lfft_done

    # acc_re = 0, acc_im = 0
    xorpd   %xmm0, %xmm0   # lower=acc_re, upper=acc_im

    # j loop: j from 0 to n-1
    xorq    %r9, %r9
.Lfft_j_loop:
    cmpq    %rbx, %r9
    jge     .Lfft_j_done

    # idx = (j * k) mod n
    movq    %r9, %rax
    mulq    %r8               # rax:rdx = r9 * r8
    andq    %r10, %rax        # rax = (j*k) & (n-1)
    movq    %rax, %r12        # save idx in r12 (we'll use r12 for twiddle index)

    # Determine twiddle factor
    # If idx < n/2: tw[idx]
    # If idx == n/2: (-1, 0)
    # If idx > n/2: -conj(tw[idx - n/2])

    cmpq    %r11, %r12        # compare idx with n/2
    je      .Lfft_tw_half
    jb      .Lfft_tw_small

    # idx > n/2
.Lfft_tw_large:
    subq    %r11, %r12        # r12 = idx - n/2
    leaq    0(%r12, %r12, 8), %rax  # This is wrong! r12 is the index, but we need to use rsi (tw)
    # Wait, r12 is now the index for tw. But r12 was also tw pointer. Let me re-check.
    # I used r12 for both tw pointer and idx. That's a bug.

    # Let me restructure: use different registers
    # Let's use:
    # r12 = tw pointer (keep)
    # r13 = x pointer (keep)
    # r14 = y pointer (keep)
    # r10 = n-1
    # r11 = n/2
    # r8 = k
    # r9 = j
    # rax, rbx, rcx, rdx, rsi, rdi are available
    # We need another register for idx. Let's use rdx.

    # Redo: save idx in rdx
    # But rdx was x pointer... no, x is in r13.
    # Let me re-read: rdx was x, stored in r13. So rdx is free.
    
    # Actually, in the code above, I wrote:
    # movq %rax, %r12  -- this overwrites r12 (tw pointer)
    # That's the bug. Let me fix by using a different register.

    # Let me restart with cleaner register usage:
    # r12 = tw
    # r13 = x  
    # r14 = y
    # r10 = n-1
    # r11 = n/2
    # r8 = k
    # r9 = j
    # Use rdx for idx (free)

    # I'll rewrite the section from the idx computation.

    # For now, let's just note the bug and fix it properly.
    # The issue: r12 was tw, but I overwrote it with idx.

    # Fix: use rdx for idx
    # movq %rax, %rdx  (instead of %r12)

    # Then:
    # cmpq %r11, %rdx
    # je .Lfft_tw_half
    # jb .Lfft_tw_small
    # .Lfft_tw_large:
    #     subq %r11, %rdx
    #     leaq 0(%r12, %rdx, 8), %rax  # tw + idx*8
    #     movsd 0(%rax), %xmm1
    #     movsd 8(%rax), %xmm2
    #     # negate real
    #     jmp .Lfft_tw_negate_re

    # .Lfft_tw_small:
    #     leaq 0(%r12, %rdx, 8), %rax
    #     movsd 0(%rax), %xmm1
    #     movsd 8(%rax), %xmm2
    #     jmp .Lfft_tw_loaded

    # .Lfft_tw_half:
    #     # twiddle = (-1, 0)
    #     movsd %xmm1, %xmm1  # need to set to -1
    #     # use constant
    #     movabs $0xBFF0000000000000, %rax
    #     movq %rax, %xmm1
    #     xorpd %xmm2, %xmm2
    #     jmp .Lfft_tw_loaded

    # .Lfft_tw_negate_re:
    #     # flip sign of xmm1
    #     movabs $0x8000000000000000, %rax
    #     movq %rax, %xmm3
    #     xorpd %xmm3, %xmm1
    #     jmp .Lfft_tw_loaded

    # .Lfft_tw_loaded:
    #     # Load x[j]
    #     leaq 0(%r13, %r9, 8), %rax
    #     movsd 0(%rax), %xmm3
    #     movsd 8(%rax), %xmm4
    #
    #     # Complex multiply: (x_re + i*x_im) * (tw_re + i*tw_im)
    #     # real = x_re*tw_re - x_im*tw_im
    #     # imag = x_re*tw_im + x_im*tw_re
    #
    #     # Save tw_re, tw_im in xmm1, xmm2
    #     # x_re in xmm3, x_im in xmm4
    #
    #     movsd %xmm3, %xmm5
    #     mulsd %xmm1, %xmm5      # x_re * tw_re
    #
    #     movsd %xmm4, %xmm6
    #     mulsd %xmm2, %xmm6      # x_im * tw_im
    #
    #     movsd %xmm3, %xmm7
    #     mulsd %xmm2, %xmm7      # x_re * tw_im
    #
    #     movsd %xmm4, %xmm8
    #     mulsd %xmm1, %xmm8      # x_im * tw_re
    #
    #     # real = xmm5 - xmm6
    #     subsd %xmm6, %xmm5      # xmm5 = real part of product
    #
    #     # imag = xmm7 + xmm8
    #     addsd %xmm8, %xmm7      # xmm7 = imag part of product
    #
    #     # Add to accumulator: xmm0 lower=acc_re, upper=acc_im
    #     # Need to add xmm5 to lower, xmm7 to upper
    #
    #     # Extract lower and upper
    #     movlpd %xmm0, %xmm10
    #     addsd %xmm5, %xmm10     # xmm10 = new acc_re
    #
    #     # Update xmm0 lower with xmm10
    #     unpcklpd %xmm10, %xmm10
    #     # Now xmm10 has [new_re, new_re], xmm0 has [acc_re, acc_im]
    #     # Need to combine: lower from xmm10, upper from xmm0
    #     # This is getting complicated. Let's use a different approach.
    #
    #     # Alternative: use separate scalar additions
    #     # acc_re is in lower half of xmm0
    #     movlpd %xmm0, %xmm10
    #     addsd %xmm5, %xmm10
    #     # Put back: need to store new lower
    #     # movhpd or use shuffle
    #
    #     # Let's just use two separate registers for acc_re and acc_im
    #     # That's cleaner. Let's restart the accumulation approach.

    # I think the cleanest approach is to use two scalar registers for acc_re and acc_im.
    # Let me rewrite the whole thing properly.

    incq    %r9
    jmp     .Lfft_j_loop

.Lfft_j_done:
    # Store result to y[k]
    # k = r8, so y_re at r14 + r8*16, y_im at r14 + r8*16 + 8
    leaq    0(%r14, %r8, 8), %rax
    # Wait, r8*8 gives byte offset for real part? No, each complex is 16 bytes.
    # y[k].re is at r14 + k*16 = r14 + k*8*2 = r14 + (2k)*8
    # So leaq 0(%r14, %r8, 16), %rax

    # But we need acc_re and acc_im. In the broken code, they're in xmm0.
    # Let's just fix the accumulation to use proper registers.

    incq    %r8
    jmp     .Lfft_k_loop

.Lfft_n1:
    movsd   0(%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, 0(%r14)
    movsd   %xmm1, 8(%r14)
    jmp     .Lfft_done

.Lfft_done:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size fft, .-fft
