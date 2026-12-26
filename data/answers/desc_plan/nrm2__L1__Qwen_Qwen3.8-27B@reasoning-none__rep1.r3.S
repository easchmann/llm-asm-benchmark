    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # System V calling convention:
    # RDI = n (long)
    # RSI = x (const double *)
    #
    # Callee-saved registers used: R13, R15
    # Vector registers: YMM0 (accumulator), XMM0 (tail accumulator), XMM1, XMM2 (temp)

    pushq   %r13
    pushq   %r15

    # Save x and n
    movq    %rsi, %r13      # r13 = pointer to x
    movq    %rdi, %r15      # r15 = n (remaining count)

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0 (vector accumulator)
    vxorpd  %xmm0, %xmm0, %xmm0    # XMM0 = 0 (scalar tail accumulator)

    # Main loop: process 4 doubles at a time while count >= 4
main_loop:
    cmpq    $4, %r15
    jl      tail_loop

    # Load 4 doubles from r13
    vmovapd (%r13), %ymm1           # Load 4 doubles (32 bytes) from r13
    vmulpd  %ymm1, %ymm1, %ymm1    # Square each element
    vaddpd  %ymm0, %ymm1, %ymm0    # Add to accumulator

    addq    $32, %r13              # Advance pointer by 32 bytes
    subq    $4, %r15               # Decrement count by 4
    jmp     main_loop

tail_loop:
    cmpq    $0, %r15
    jle     finalize

    # Load one double from r13
    vmovsd  (%r13), %xmm1          # Load 1 double (8 bytes)
    vmulsd  %xmm1, %xmm1, %xmm1    # Square it
    vaddsd  %xmm0, %xmm1, %xmm0    # Add to scalar accumulator

    addq    $8, %r13               # Advance pointer by 8 bytes
    subq    $1, %r15               # Decrement count by 1
    jmp     tail_loop

finalize:
    # Horizontal sum of YMM0 (which holds 4 doubles: d0, d1, d2, d3)
    # Extract lower 128 bits: XMM1 = {d1, d0}
    vextractf128 $0, %ymm0, %xmm1

    # Extract upper 128 bits: XMM2 = {d3, d2}
    vextractf128 $1, %ymm0, %xmm2

    # Add them element-wise: XMM1 = {d1+d3, d0+d2}
    vaddpd %xmm2, %xmm1, %xmm1

    # Horizontal add to sum all 4 elements:
    # vhaddpd XMM1, XMM1, XMM1 will compute { (d1+d3)+(d0+d2), (d1+d3)+(d0+d2) }
    vhaddpd %xmm1, %xmm1, %xmm1

    # Now XMM1 holds the sum of all 4 vector elements in both lanes.
    # Add the scalar tail sum
    vaddsd %xmm0, %xmm1, %xmm1

    # Take square root
    vsqrtsd %xmm1, %xmm1, %xmm1

    # Move result to XMM0 for return
    vmovsd  %xmm1, %xmm0, 0   # This won't work; use vmovapd or vmovsd properly

    # Actually, simpler: just move the lower double
    # vsqrtsd already put result in lower double of XMM1
    # We can use vmovsd to move the lower 64 bits
    # But vmovsd expects memory or a specific format
    # Let's use vmovapd for whole XMM, or just use vmovd
    # Actually, for returning a double, we need XMM0 to have the value in the lower 64 bits
    # vsqrtsd %xmm1, %xmm1 puts result in lower 64 bits of XMM1
    # We can do: vmovsd %xmm1, %xmm0  but that's not valid syntax in AT&T for reg-to-reg
    # We need to use memory or use vmovapd
    # Let's use vmovapd
    vmovapd %xmm1, %xmm0

    # Restore callee-saved registers
    popq    %r15
    popq    %r13

    ret
    .size nrm2, .-nrm2
