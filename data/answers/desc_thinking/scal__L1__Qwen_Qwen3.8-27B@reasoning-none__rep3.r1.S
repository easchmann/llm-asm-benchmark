    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments (System V calling convention, x86-64):
    #   %rdi  = n (long)
    #   %xmm0 = a (double)
    #   %rsi  = x (double *)

    # Save a in %xmm1 (caller-saved, no need to preserve)
    movapd %xmm0, %xmm1

    # Set up loop counter: n elements
    movq   %rdi, %rcx

.Lscal_loop:
    # Load x[i], multiply by a, store back
    movsd  (%rsi), %xmm0
    mulsd  %xmm1, %xmm0
    movsd  %xmm0, (%rsi)

    # Advance pointer, decrement counter
    addq   $8, %rsi
    decq   %rcx
    jnz    .Lscal_loop

    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
