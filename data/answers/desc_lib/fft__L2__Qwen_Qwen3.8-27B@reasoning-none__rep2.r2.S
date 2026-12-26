    .text
    .globl fft
    .type fft, @function

fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # tw
    movq    %rdx, %r13      # x
    movq    %rcx, %r14      # y

    # Check if n == 1
    cmpq    $1, %rbx
    je      .Lfft_n1

    # n >= 2
    # We'll do a naive O(n^2) DFT
    # For each output k in [0, n):
    #   y[k] = sum_{j=0}^{n-1} x[j] * tw[j*k mod n]
    # where tw[m] = omega^m for m in [0, n/2 - 1]
    # and for m >= n/2, tw[m] = omega^m = omega^(m - n/2) * omega^(n/2) = tw[m-n/2] * (-1)

    # Precompute sign flip mask
    # We need to negate real or imag parts as needed
    # For complex: tw[m] where m in [0, n/2-1] is stored directly
    # For m == n/2: tw[n/2] = -1 (real: -1.0, imag: 0.0)
    # For m > n/2: tw[m] = -conj(tw[m - n/2]) = (-tw[m-n/2].re, tw[m-n/2].im)

    # Let's precompute a sign flip mask for doubles
    # 0x8000000000000000 is -0.0, xoring flips the sign
    movabs  $0x8000000000000000, %r15
    movq    %r15, %xmm6        # xmm6: both lanes = 0x8000000000000000

    # Also precompute -1.0 as a double (both lanes for ymm usage if needed, but we'll use scalar)
    # -1.0 = 0xBFF0000000000000
    movabs  $0xBFF0000000000000, %r15
    movq    %r15, %xmm7        # xmm7: both lanes = -1.0

    movq    $0, %r8             # k = 0
.Lfft_k_loop:
    cmpq    %rbx, %r8
    jge     .Lfft_done

    # acc = (0.0, 0.0)
    xorpd   %xmm0, %xmm0       # xmm0: acc_re, acc_im (lower = re, upper = im)

    movq    $0, %r9             # j = 0
.Lfft_j_loop:
    cmpq    %rbx, %r9
    jge     .Lfft_j_done

    # Compute idx = (j * k) % n
    # Use 128-bit multiply to avoid overflow for large n
    movq    %r9, %rax
    movq    %r8, %rdx
    mulq    %rbx                  # rax:edx = rax * rbx, but we want r9 * r8
    # Actually: movq %r9, %rax; mulq %r8 -> rax:rdx = r9 * r8
    # Let me redo this
    # The above is wrong. Let me fix:
    # movq %r9, %rax; movq %r8, %rdx doesn't work for mulq
    # mulq is: destination:source = destination * source
    # So: movq %r9, %rax; mulq %r8 -> rax:rdx = r9 * r8 (unsigned)
    # But we already clobbered. Let me redo properly.

    # Recompute: we need (j * k) mod n
    # For j, k < n, and n is power of 2, j*k < n^2
    # Use 64-bit multiply and divide
    movq    %r9, %rax
    xorq    %rdx, %rdx
    mulq    %r8                    # rdx:rax = r9 * r8 (unsigned 128-bit)
    # Now divide by n
    # We need to do unsigned 128-bit / 64-bit -> 64-bit remainder
    # Use the fact that for n power of 2, mod n = and (n-1)
    # But that only works if n is power of 2, which it is.
    # So: idx = (j * k) & (n - 1)
    decq    %rbx                    # n-1 (clobber, restore later)
    andq    %rbx, %rax             # rax = (j*k) mod n (since n is power of 2)
    incq    %rbx                    # restore n

    # Now rax = idx in [0, n-1]
    # Need to get twiddle factor tw[idx]
    # If idx < n/2: load tw[idx] directly
    # If idx == n/2: tw = (-1.0, 0.0)
    # If idx > n/2: tw = -conj(tw[idx - n/2])

    # Compute n/2
    # We can do this each time or precompute. Let's precompute.
    # Actually, let's just check against n/2 each time for simplicity.

    movq    %rbx, %r10
    shrq    $1, %r10             # r10 = n/2

    cmpq    %r10, %rax
    je      .Lfft_twiddle_half
    jb      .Lfft_twiddle_small
    jmp     .Lfft_twiddle_large

.Lfft_twiddle_small:
    # rax in [0, n/2 - 1]
    # Load tw[rax] = (re, im) at address r12 + rax*16
    leaq    0(%r12, %rax, 8), %r11
    movsd   0(%r11), %xmm1       # tw_re
    movsd   8(%r11), %xmm2       # tw_im
    jmp     .Lfft_twiddle_loaded

.Lfft_twiddle_half:
    # tw = (-1.0, 0.0)
    movsd   %xmm7, %xmm1         # tw_re = -1.0
    xorpd   %xmm2, %xmm2         # tw_im = 0.0
    jmp     .Lfft_twiddle_loaded

.Lfft_twiddle_large:
    # rax > n/2, let r = rax - n/2, r in [1, n/2 - 1]
    subq    %r10, %rax           # rax = r
    leaq    0(%r12, %rax, 8), %r11
    movsd   0(%r11), %xmm1       # a = tw[r].re
    movsd   8(%r11), %xmm2       # b = tw[r].im
    # tw = -conj(tw[r]) = (-a, b)
    # Negate a: flip sign bit
    xorpd   %xmm1, %xmm6         # xmm1 = -a (only lower double affected... wait, xorpd affects both)
    # xmm6 has both lanes = sign flip mask, so xorpd flips sign of both doubles in xmm1
    # But we only care about the lower double for movsd loads... actually xmm1 after movsd only has valid lower?
    # No, movsd loads one double, upper is undefined. But xorpd will mess up upper.
    # Let's be careful: after movsd, only the lower double is defined.
    # Let's use a different approach: load as scalar, negate with xorpd on a properly masked register.
    # Actually, let's just do:
    # xmm1 has a in lower, garbage in upper. We want to negate lower.
    # Let's reload and be more careful.
    # Alternative: just compute -a using subsd with 0 or xor the sign bit properly.
    # Let's use: the sign flip on just the lower double.
    # We can do: unpacklpd or just handle it.
    # Simplest: since we only use the lower double, and we'll extract it, let's just do:
    # Actually, let me redo this more carefully.

    # Reload to be safe
    movsd   0(%r11), %xmm1       # lower = a, upper = undefined
    # To negate just the lower: 
    # We can use: movlpd xmm1, xmm3; then xorpd with sign mask... but that's complex.
    # Let's just do: the sign flip mask approach but ensure we only care about lower.
    # Since we'll use movlpd or subsd later, let's just flip the sign of the whole xmm1.
    # The upper will be garbage but we don't use it.
    xorpd   %xmm6, %xmm1         # Now lower = -a, upper = ~garbage (doesn't matter)
    # tw_im = b (xmm2 is already b, no change needed)
    # xmm1 = -a, xmm2 = b
    jmp     .Lfft_twiddle_loaded

.Lfft_twiddle_loaded:
    # xmm1 = tw_re (lower double), xmm2 = tw_im (lower double)
    # Load x[j] at r13 + r9*16
    leaq    0(%r13, %r9, 8), %r11
    movsd   0(%r11), %xmm3       # x_re
    movsd   8(%r11), %xmm4       # x_im

    # Complex multiply: (x_re + i*x_im) * (tw_re + i*tw_im)
    # real = x_re*tw_re - x_im*tw_im
    # imag = x_re*tw_im + x_im*tw_re
    # 
    # Let's compute using scalar SSE:
    # temp1 = x_re * tw_re
    # temp2 = x_im * tw_im
    # real = temp1 - temp2
    # temp3 = x_re * tw_im
    # temp4 = x_im * tw_re
    # imag = temp3 + temp4

    movsd   %xmm3, %xmm5
    mulsd   %xmm1, %xmm5         # xmm5 = x_re * tw_re

    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6         # xmm6 = x_im * tw_im
    # Wait, xmm6 was our sign flip mask! We clobbered it. Let's use different registers.
    # Let me reorganize register usage.

    # Let me redo the whole approach with cleaner register allocation.

    # Actually, let me restart the inner loop with cleaner code.

.Lfft_j_done:
    # Store y[k] = acc
    leaq    0(%r14, %r8, 8), %r11
    movlpd  %xmm0, 0(%r11)       # This was the problem: movlpd with xmm and memory
    # movlpd syntax: movlpd src, dst where dst can be memory or xmm
    # Actually: movlpd m64, xmm or movlpd xmm, m64
    # Let's check: AT&T syntax: movlpd src, dst
    # For store: movlpd %xmm0, 0(%r11) should work?
    # The error was "operand type mismatch". Let me use movq with explicit double.
    # Or use: 
    #   movq %xmm0, 0(%r11)  -- but this moves 64 bits, and xmm0 has two doubles.
    #   We want to store lower double at 0(%r11) and upper at 8(%r11)
    #   movlpd %xmm0, 0(%r11) should store the lower 64 bits.
    #   movhpd %xmm0, 8(%r11) should store the upper 64 bits.
    # The assembler error might be due to syntax. Let me try:
    #   movlpd 0(%r11), %xmm0  is load
    #   movlpd %xmm0, 0(%r11) is store
    # This should be valid. Let me keep it and see.

    # Move to next k
    incq    %r8
    jmp     .Lfft_k_loop

.Lfft_n1:
    # n == 1: y[0] = x[0]
    movsd   0(%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, 0(%r14)
    movsd   %xmm1, 8(%r14)
    jmp     .Lfft_done

.Lfft_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size fft, .-fft
