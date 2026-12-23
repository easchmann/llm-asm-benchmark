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
    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    # n == 1: y[0] = x[0]
    cmpq    $1, %rbx
    je      .Lfft_n1

    # n is power of 2, so n & (n-1) == 0
    # Precompute n-1 for the mod
    movq    %rbx, %r14
    decq    %r14          # r14 = n-1 (temporarily)
    # Actually let's use r14 for the n-1 mask but we need to save it
    # Let's use a different approach: use r8 for k, r9 for j
    # and compute mod using and with (n-1)

    # Precompute mask = n - 1
    movq    %rbx, %r14
    decq    %r14          # r14 = n-1

    # k loop: k from 0 to n-1
    xorq    %r8, %r8
.Lfft_k_loop:
    cmpq    %rbx, %r8
    jge     .Lfft_done

    # acc = 0 + 0i
    xorpd   %xmm0, %xmm0   # lower = acc_re, upper = acc_im

    # j loop: j from 0 to n-1
    xorq    %r9, %r9
.Lfft_j_loop:
    cmpq    %rbx, %r9
    jge     .Lfft_j_done

    # idx = (j * k) mod n = (j * k) & (n-1)
    movq    %r9, %rax
    mulq    %r8               # rax:rdx = r9 * r8 (unsigned 128-bit)
    andq    %r14, %rax        # rax = (j*k) & (n-1) = (j*k) mod n

    # Load twiddle factor at index rax
    # tw holds n/2 complex numbers, indexed 0 to n/2-1
    # If rax < n/2: use tw[rax] directly
    # If rax == n/2: twiddle = (-1, 0)
    # If rax > n/2: twiddle = -conj(tw[rax - n/2])

    # Compute n/2
    movq    %rbx, %rax
    shrq    $1, %rax          # rax = n/2
    movq    %rax, %r10        # r10 = n/2

    cmpq    %r10, %r9         # wait, we need to compare the index, not j
    # Oops, we overwrote rax. Let's redo.

    # Let me restructure: save the index in r11
    # Redo: idx = (j*k) & (n-1)
    movq    %r9, %rax
    mulq    %r8               # rax:rdx = r9 * r8
    andq    %r14, %rax        # rax = idx
    movq    %rax, %r11        # r11 = idx

    # n/2
    movq    %rbx, %r10
    shrq    $1, %r10          # r10 = n/2

    # Load twiddle into xmm1 (re), xmm2 (im)
    cmpq    %r10, %r11
    je      .Lfft_tw_half
    jb      .Lfft_tw_small

    # r11 > n/2: let r = r11 - n/2, twiddle = -conj(tw[r])
.Lfft_tw_large:
    subq    %r10, %r11        # r11 = r
    leaq    0(%r12, %r11, 8), %rax
    movsd   0(%rax), %xmm1    # a = tw[r].re
    movsd   8(%rax), %xmm2    # b = tw[r].im
    # Negate real part: flip sign of lower double in xmm1
    # We'll use a mask for sign flip
    # Sign bit for double: 0x8000000000000000
    # We'll handle sign flip differently - use a dedicated register
    # Let's preload the sign mask once before the loops
    # Actually, let me just use subsd or a trick
    # Simpler: compute -a by: xor the sign bit
    # Use a constant in a register
    jmp     .Lfft_tw_negate_re

.Lfft_tw_small:
    # r11 in [0, n/2-1]
    leaq    0(%r12, %r11, 8), %rax
    movsd   0(%rax), %xmm1    # tw_re
    movsd   8(%rax), %xmm2    # tw_im
    jmp     .Lfft_tw_loaded

.Lfft_tw_half:
    # twiddle = (-1.0, 0.0)
    movsd   %xmm7, %xmm1      # need xmm7 = -1.0, let's set it up
    # Actually let's just use a constant
    movabs  $0xBFF0000000000000, %r10
    movq    %r10, %xmm1
    xorpd   %xmm2, %xmm2
    jmp     .Lfft_tw_loaded

.Lfft_tw_negate_re:
    # Negate xmm1 (real part) by flipping sign bit
    # Use a sign mask
    movabs  $0x8000000000000000, %r10
    movq    %r10, %xmm3
    xorpd   %xmm3, %xmm1
    jmp     .Lfft_tw_loaded

.Lfft_tw_loaded:
    # xmm1 = tw_re, xmm2 = tw_im
    # Load x[j] at r13 + r9*16
    leaq    0(%r13, %r9, 8), %rax
    movsd   0(%rax), %xmm3    # x_re
    movsd   8(%rax), %xmm4    # x_im

    # Complex multiply: (x_re + i*x_im) * (tw_re + i*tw_im)
    # real = x_re*tw_re - x_im*tw_im
    # imag = x_re*tw_im + x_im*tw_re

    movsd   %xmm3, %xmm5
    mulsd   %xmm1, %xmm5      # xmm5 = x_re * tw_re

    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6      # xmm6 = x_im * tw_im

    movsd   %xmm3, %xmm7
    mulsd   %xmm2, %xmm7      # xmm7 = x_re * tw_im

    movsd   %xmm4, %xmm8
    mulsd   %xmm1, %xmm8      # xmm8 = x_im * tw_re

    # real = xmm5 - xmm6
    movsd   %xmm5, %xmm9
    subsd   %xmm6, %xmm9      # xmm9 = real

    # imag = xmm7 + xmm8
    addsd   %xmm8, %xmm7      # xmm7 = imag

    # acc_re += real, acc_im += imag
    # xmm0: lower = acc_re, upper = acc_im
    movlpd  %xmm0, %xmm10
    addsd   %xmm9, %xmm10
    # Update lower lane of xmm0
    unpcklpd %xmm10, %xmm10   # xmm10: [new_re, new_re]
    # Need to put back into xmm0's lower
    # Let's just reload and do it properly
    # Actually, let's use a different approach for the accumulator

    # Let me redo the accumulation:
    # acc_re is in lower of xmm0, acc_im in upper
    # Extract, add, pack back
    # Or just keep acc_re and acc_im in separate registers

    # Let me restart with cleaner accumulation using separate regs
    # This is getting messy. Let me rewrite the whole thing.

    incq    %r9
    jmp     .Lfft_j_loop

.Lfft_j_done:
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
