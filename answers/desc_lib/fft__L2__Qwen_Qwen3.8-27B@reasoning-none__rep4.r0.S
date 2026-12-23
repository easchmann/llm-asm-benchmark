    .text
    .globl fft
    .type fft, @function

fft:
    # %rdi = n, %rsi = tw, %rdx = x, %rcx = y
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12     # n
    movq    %rdi, %r13
    shrq    $1, %r13       # n/2
    movq    %rsi, %r14     # tw
    movq    %rdx, %r15     # x
    movq    %rcx, %rbp     # y

    cmpq    $1, %r12
    je      .Ln1

    # Loop k = 0 to n-1
    xorq    %r11, %r11     # k

.Lkloop:
    # y_k = sum_{j=0}^{n-1} x_j * omega^{jk}
    # acc_real = 0, acc_imag = 0
    xorpd   %xmm0, %xmm0   # [0, 0] as acc (we'll use scalar)
    movsd   $0, %xmm0      # not quite, let me use scalar
    # Use: acc_real in xmm0, acc_imag in xmm1, as scalar doubles
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    # Now xmm0 = 0.0 (real acc), xmm1 = 0.0 (imag acc)
    # Actually xorpd gives [0,0], we just use the low 64 bits.

    xorq    %r10, %r10     # j = 0

    cmpq    $0, %r11
    je      .Lk0

.Ljloop:
    # Load x_j: real = x[2*j], imag = x[2*j+1]
    # x is at %r15
    leaq    (%r15, %r10, 16), %rax
    movsd   (%rax), %xmm2          # xr
    movsd   8(%rax), %xmm3         # xi

    # m = (j * k) mod n
    movq    %r10, %rax
    mulq    %r11
    divq    %r12
    # %rdx = remainder = m
    movq    %rdx, %r9

    # Get omega^m
    cmpq    %r13, %r9
    jl      .Lm_small

    # m >= n/2: factor = -tw[m - n/2]
    subq    %r13, %r9
    leaq    (%r14, %r9, 16), %rax
    movsd   (%rax), %xmm4          # fr
    movsd   8(%rax), %xmm5         # fi
    # Negate
    xorpd   %xmm4, %xmm4
    # Wait, xorpd with 0 doesn't negate. I need to flip sign bit.
    # Let me use: 
    #   Actually for scalar, I can just negate:
    #   I'll reload and negate properly.
    movsd   (%rax), %xmm4
    movsd   8(%rax), %xmm5
    # Negate each:
    #   Use: movsd, then... I need to negate.
    #   Let me use: 
    #     For scalar double, negate: 
    #       I can do: 
    #         movmskpd? No.
    #       Simplest: 
    #         Let me just multiply by -1.0
    #   Or: I'll handle the sign in the multiply.
    #   Let me just note: if m >= n/2, we negate the factor.
    #   I'll do: fr = -fr, fi = -fi
    #   To negate a scalar double in xmm:
    #     I can use: 
    #       Let me define -1.0 on stack.
    #   This is getting complicated. Let me just:
    #     For the negative case, I'll compute the product and then negate the result.
    #   Actually simpler: just negate fr and fi by XORing the sign bit.
    #   For double, sign bit is bit 63.
    #   I can do: 
    #     movq %xmm4, %rax
    #     xorq $0x8000000000000000, %rax
    #     movq %rax, %xmm4
    #   But that's 3 instructions per value.
    #   Let me just use a constant -1.0.

    # I'll put -1.0 on the stack.
    # Actually, let me just do the multiply with a sign flag.
    # I'll set %r8 = 1 for positive, -1 for negative (conceptually).
    # Then multiply the product by sign.
    # 
    # Even simpler: after computing the product, if m >= n/2, negate the product.
    # I'll handle that after the multiply.
    mov     %r9, %r8          # save m-n/2, and we know it's negative case
    jmp     .Ldo_product

.Lm_small:
    leaq    (%r14, %r9, 16), %rax
    movsd   (%rax), %xmm4          # fr
    movsd   8(%rax), %xmm5         # fi
    xorq    %r8, %r8               # sign = positive

.Ldo_product:
    # x_j = (xr + xi*i), w = (fr + fi*i)
    # product = (xr*fr - xi*fi) + (xr*fi + xi*fr)*i
    #
    # real = xr*fr - xi*fi
    # imag = xr*fi + xi*fr
    mulsd   %xmm4, %xmm2           # xr*fr  (xmm2 was xr)
    mulsd   %xmm5, %xmm3           # xi*fi  (xmm3 was xi)
    subsd   %xmm3, %xmm2           # xr*fr - xi*fi = real
    # Save real
    movsd   %xmm2, %xmm6           # real = xmm6
    
    # Reload xr, xi for imag computation
    leaq    (%r15, %r10, 16), %rax
    movsd   (%rax), %xmm2          # xr
    movsd   8(%rax), %xmm3         # xi
    mulsd   %xmm5, %xmm2           # xr*fi
    mulsd   %xmm4, %xmm3           # xi*fr
    addsd   %xmm3, %xmm2           # xr*fi + xi*fr = imag
    movsd   %xmm2, %xmm7           # imag = xmm7

    # If negative case (r8 != 0), negate real and imag
    testq   %r8, %r8
    jne     .Lneg_product
    jmp     .Ladd_acc

.Lneg_product:
    # Negate real and imag
    # Use: XOR sign bit
    movq    %xmm6, %rax
    xorq    $0x8000000000000000, %rax
    movq    %rax, %xmm6
    movq    %xmm7, %rax
    xorq    $0x8000000000000000, %rax
    movq    %rax, %xmm7

.Ladd_acc:
    # acc_real += real, acc_imag += imag
    # acc in xmm0 (real), xmm1 (imag)
    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm1

    incq    %r10
    cmpq    %r12, %r10
    jne     .Ljloop

    # Store y_k = (acc_real, acc_imag)
    leaq    (%rbp, %r11, 16), %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)

    incq    %r11
    cmpq    %r12, %r11
    jne     .Lkloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Ln1:
    # n == 1: y_0 = x_0
    movq    %rdx, %rax       # x
    movq    %rcx, %rdx       # y
    movsd   (%rax), %xmm0
    movsd   (%rdx), %xmm1    # dummy, don't care
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    leaq    (%rdx), %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Lk0:
    # k == 0: y_0 = sum_{j=0}^{n-1} x_j (since omega^0 = 1)
    xorq    %r10, %r10
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

.Lk0_jloop:
    leaq    (%r15, %r10, 16), %rax
    movsd   (%rax), %xmm2
    movsd   8(%rax), %xmm3
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm1
    incq    %r10
    cmpq    %r12, %r10
    jne     .Lk0_jloop

    leaq    (%rbp), %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)

    # k=0 done, proceed to k=1
    incq    %r11
    cmpq    %r12, %r11
    jne     .Lkloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size fft, .-fft
