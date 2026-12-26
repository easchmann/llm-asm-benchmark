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
    #
    # Complex numbers are interleaved: (re, im) pairs.
    # x[j] = (x[2j], x[2j+1])
    # y[k] = (y[2k], y[2k+1])
    # tw[m] = (tw[2m], tw[2m+1])
    #
    # We need to compute:
    #   y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
    # where w(m) = tw[m] for m < n/2, and w(m) = -tw[m - n/2] for m >= n/2
    # (with w(0) = 1 when n == 1)
    #
    # This is essentially an unoptimized DFT. For n=1, y[0] = x[0].
    #
    # Strategy:
    #   - Handle n == 1 separately (trivial case)
    #   - For n >= 2:
    #       Precompute the full w array of length n (complex).
    #       Then for each k, compute the dot product using the precomputed w.
    #       But note: w depends on k because the index is j*k mod n.
    #       Actually, w is fixed as a function of m = j*k mod n.
    #       So for a given k, we need to access w[(j*k) mod n] for each j.
    #
    # Let's precompute w[0..n-1] as an array of complex doubles (2*n doubles).
    # Then for each k from 0 to n-1, and each j from 0 to n-1:
    #   let m = (j * k) mod n
    #   accumulate x[j] * w[m] into y[k]
    #
    # This is O(n^2) which is fine for small n, but the problem says n is a power of 2
    # at least 1, with no upper bound specified. However, we just need a correct
    # implementation.
    #
    # Since we cannot call malloc, we need to be careful about allocating w.
    # We can either:
    #   1. Use the stack if n is small enough
    #   2. Use a fixed-size buffer on the stack with a limit
    #
    # Actually, we don't need to store all of w at once. We can compute w[m] on the fly.
    # But w[m] requires tw[m % (n/2)] with a sign. Let me think...
    #
    # w(m):
    #   if n == 1: w(0) = 1
    #   if n >= 2:
    #     let m2 = m mod (n/2)  ... wait, no.
    #     The definition says:
    #       w(m) = tw[m] for 0 <= m < n/2
    #       w(m) = -tw[m - n/2] for n/2 <= m < n
    #
    # So w is essentially tw extended with the negative of tw.
    # w[0..n/2-1] = tw[0..n/2-1]
    # w[n/2..n-1] = -tw[0..n/2-1]
    #
    # So w is a specific array of length n. We can precompute it if we have space.
    #
    # For simplicity, let's just do the O(n^2) computation directly without precomputing w,
    # by computing each w(m) on the fly from tw.
    #
    # For a given m:
    #   if m < n/2:  w_re = tw[2*m],       w_im = tw[2*m+1]
    #   else:        w_re = -tw[2*(m-n/2)], w_im = -tw[2*(m-n/2)+1]
    #
    # Let me implement this with nested loops.
    #
    # Registers to use (save callee-saved if needed):
    #   rdi = n (save it)
    #   rsi = tw (save it)
    #   rdx = x
    #   rcx = y
    #   We'll use: rbx, rbp, r12-r15, xmm0-xmm15
    #   Need to save rbx, rbp, r12-r15 if we modify them.

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp        # alignment padding / spill area

    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %r13       # r13 = tw
    movq    %rdx, %r14       # r14 = x
    movq    %rcx, %r15       # r15 = y

    # Check if n == 1
    cmpq    $1, %r12
    je      .L_n_eq_1

.L_main_loop_setup:
    # r12 = n, r13 = tw, r14 = x, r15 = y
    # We'll compute y[k] for k = 0 to n-1

    # Outer loop over k
    xorq    %rbx, %rbx       # rbx = k

.L_outer:
    # Initialize y[k] = (0, 0)
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15, %rbx, 4)      # y[2k] = 0.0
    movsd   %xmm0, 8(%r15, %rbx, 4)     # y[2k+1] = 0.0

    # Inner loop over j
    xorq    %r13, %r13       # Can't use r13, it holds tw. Use r11 or another reg.
    # Let me reorganize. I'll use:
    #   r12 = n
    #   r13 = tw
    #   r14 = x
    #   r15 = y
    #   rbx = k
    #   For inner loop, I need j, and a running complex sum (re, im).
    #   I'll use r11 for j, and xmm0 for real part of accumulator, xmm1 for imag part.
    #   Actually, let me use xmm0 for the complex accumulator as two doubles: low=real, high=imag.

    xorq    %r11, %r11       # r11 = j

.L_inner:
    # Compute m = (j * k) mod n
    # j is r11, k is rbx, n is r12
    # We need (r11 * rbx) % r12
    # Use mul for 64-bit? j and k can be large. Let's use imul and then mod.
    # Actually, since n is a power of 2, mod n is just AND with (n-1).
    # n is a power of 2, so m = (j * k) & (n - 1)

    # Compute n-1
    leaq    -1(%r12), %rax   # rax = n - 1
    movq    %r11, %rcx
    mulq    %rbx             # rcx * rbx, result in rdx:rax
    andq    %rax, %rax       # rax = (j*k) mod n  (since n is power of 2, this is correct)
    # Wait, andq rax, rax doesn't do what I want. I need rax = rax & (n-1).
    # Let me redo this.

.L_inner2:
    # Recompute properly
    movq    %r11, %rax
    mulq    %rbx             # rdx:rax = r11 * rbx
    leaq    -1(%r12), %rcx   # rcx = n - 1
    andq    %rcx, %rax       # rax = (j*k) mod n = m

    # Now m is in rax. Load w(m) from tw.
    # half_n = n / 2
    movq    %r12, %rcx
    sarq    $1, %rcx         # rcx = n/2

    cmpq    %rcx, %rax       # is m < n/2?
    jb      .L_w_pos

    # m >= n/2: w = -tw[m - n/2]
    subq    %rcx, %rax       # rax = m - n/2
.L_w_pos:
    # Now rax is the index into tw (0 to n/2 - 1)
    # Load tw[2*rax] and tw[2*rax+1]
    movq    %rax, %rcx
    leaq    (%r13, %rcx, 4), %rcx   # rcx = &tw[2*rax]
    movsd   (%rcx), %xmm2           # xmm2 = tw[2*midx] (real)
    movsd   8(%rcx), %xmm3          # xmm3 = tw[2*midx+1] (imag)

    # If m >= n/2, negate
    cmpq    %rcx, %rax       # Wait, I overwrote rcx. Let me fix the logic.

    # Let me redo the sign check more carefully.
    # I'll save whether we need to negate.

.L_inner3:
    # Reset and do it cleanly
    # m = (j*k) mod n is in rax from .L_inner2... but I lost it. Let me restructure.

    # This is getting messy. Let me write a cleaner version.

    # Actually, let me scrap this approach and write the whole thing cleanly.

    jmp     .L_skip_inner    # Temporary to avoid falling through during development

.L_n_eq_1:
    # n == 1: y[0] = x[0]
    movsd   (%r14), %xmm0
    movsd   %xmm0, (%r15)
    movsd   8(%r14), %xmm0
    movsd   %xmm0, 8(%r15)
    jmp     .L_done

.L_skip_inner:
    # placeholder

.L_done:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
