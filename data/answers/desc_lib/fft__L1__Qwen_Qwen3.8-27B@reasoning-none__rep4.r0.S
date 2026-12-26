    .file   "fft.S"
    .globl  fft
    .type   fft, @function

# Sign mask for flipping sign of doubles (each double has sign bit at position 63)
# For an xmm register with two doubles, the mask is 0x8000000000000000 for both.
# We'll use andnpd to flip the sign.

fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    
    # Arguments: n=%rdi, tw=%rsi, x=%rdx, y=%rcx
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = tw
    movq    %rdx, %r14    # r14 = x
    movq    %rcx, %r15    # r15 = y
    
    # Check n == 1
    cmpq    $1, %r12
    je      fft_n1
    
fft_n1:
    # y[0] = x[0]
    movsd   0(%r14), %xmm0
    movsd   8(%r14), %xmm1
    movsd   %xmm0, 0(%r15)
    movsd   %xmm1, 8(%r15)
    jmp     fft_done
    
fft_main:
    # n >= 2, power of 2
    # Precompute n_minus_1 = n - 1
    movq    %r12, %r10
    decq    %r10          # r10 = n - 1
    movq    %r12, %r11
    shrq    $1, %r11      # r11 = n/2
    
    # Load sign mask into xmm0: 0x8000000000000000 for both lanes
    # We'll use this to negate by andnpd
    # movq $0x8000000000000000, %r8
    # movq %r8, 8(%rsp)  # Hmm, this is messy. Let me just use a constant in the code.
    # Actually, I can do: 
    #   movabsq $0x8000000000000000, %r8
    #   movq %r8, (%rsp)  # But rsp changes... 
    # Let me just embed the constant differently.
    # 
    # Alternative: I'll just multiply by -1.0. Let me load -1.0 into a register.
    # I can do: 
    #   xorpd %xmm0, %xmm0
    #   addsd $-1.0, %xmm0  # Not easy in AT&T.
    #
    # Let me just use andnpd with a preloaded constant in a register.
    # I'll load it at the start.
    
    # For now, let me handle negation by using a different approach:
    # Just load the value and if we need to negate, we can use:
    #   andnpd %xmm_signmask, %xmm_reg
    # where xmm_signmask has sign bits set.
    
    # Let me create the sign mask:
    # In x86-64, I can do:
    #   movq $0x8000000000000000, %r8
    #   movq %r8, (%some_mem)
    # But I don't have a stable memory location.
    #
    # Easiest: I'll just use two separate double negations with a constant.
    # Actually, the simplest is: just don't use andnpd. Use the fact that
    # I can XOR the sign bit by loading the constant.
    #
    # Let me try this approach: I'll precompute w on the fly and handle sign by
    # checking and using a sign flip via a constant double -1.0.
    # 
    # I'll load -1.0 into %xmm0 once:
    #   I can do this by: 
    #   movsd .Lneg_one, %xmm0
    # where .Lneg_one is a data symbol.
    
    # Let me add a data section.
    
    # Actually, the cleanest in AT&T: 
    #   I can encode -1.0 as a 64-bit integer 0xBFF0000000000000
    #   movabsq $0xBFF0000000000000, %r8
    #   movq %r8, %xmm0  # This loads -1.0 into xmm0
    #   movq %r8, %xmm1  # Copy to xmm1 if needed
    
    # But I'll need xmm0 and xmm1 for other things. Let me use xmm1 for -1.0.
    
    movabsq $0xBFF0000000000000, %r8
    movq    %r8, %xmm1        # xmm1 = -1.0
    # Save xmm1? No, I'll just reload when needed, or use a dedicated register.
    # Let me use xmm6 for the -1.0 constant.
    movq    %r8, %xmm6        # xmm6 = -1.0
    
    # Outer loop: k from 0 to n-1
    movq    $0, %rax      # k = 0
    
outer_loop:
    # y[k] = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15,%rax,8)
    movsd   %xmm0, 8(%r15,%rax,8)
    
    # Inner loop: j from 0 to n-1
    movq    $0, %rcx        # j = 0
    
inner_loop:
    # m = (j * k) & (n - 1)
    movq    %rcx, %r8
    mulq    %rax            # r8:rax = j * k
    andq    %r10, %rax      # rax = m
    
    cmpq    %r11, %rax
    jb      w_positive
    
    # m >= n/2: w = -tw[m - n/2]
    subq    %r11, %rax
    leaq    (%r13,%rax,16), %r9
    movsd   0(%r9), %xmm2
    movsd   8(%r9), %xmm3
    # Negate both
    mulsd   %xmm6, %xmm2    # xmm2 = -tw[m'].real
    mulsd   %xmm6, %xmm3    # xmm3 = -tw[m'].imag
    jmp     w_loaded
    
w_positive:
    leaq    (%r13,%rax,16), %r9
    movsd   0(%r9), %xmm2
    movsd   8(%r9), %xmm3

w_loaded:
    # Load x[j]
    leaq    (%r14,%rcx,16), %r8
    movsd   0(%r8), %xmm4   # a = x[j].real
    movsd   8(%r8), %xmm5   # b = x[j].imag
    
    # Complex multiply: (a+bi)(c+di) where c=xmm2, d=xmm3
    # real = a*c - b*d
    # imag = a*d + b*c
    
    movsd   %xmm4, %xmm7
    mulsd   %xmm2, %xmm7    # xmm7 = a*c
    
    movsd   %xmm5, %xmm0
    mulsd   %xmm3, %xmm0    # xmm0 = b*d
    
    subsd   %xmm0, %xmm7    # xmm7 = a*c - b*d (real part)
    
    movsd   %xmm4, %xmm0
    mulsd   %xmm3, %xmm0    # xmm0 = a*d
    
    movsd   %xmm5, %xmm5    # Keep b
    mulsd   %xmm2, %xmm5    # xmm5 = b*c
    
    addsd   %xmm5, %xmm0    # xmm0 = a*d + b*c (imag part)
    
    addsd   %xmm7, 0(%r15,%rax,8)
    addsd   %xmm0, 8(%r15,%rax,8)
    
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      inner_loop
    
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      outer_loop

fft_done:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
