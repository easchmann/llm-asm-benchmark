    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0 (double)
    
    xorpd   %xmm0, %xmm0         # Initialize result to 0.0
    test    %rdi, %rdi
    jz      .L_return

.L_loop:
    movsd   (%rsi), %xmm1        # Load x[i]
    mulsd   (%rdx), %xmm1        # Multiply by y[i]
    addsd   %xmm1, %xmm0         # Add to result

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_loop

.L_return:
    ret
