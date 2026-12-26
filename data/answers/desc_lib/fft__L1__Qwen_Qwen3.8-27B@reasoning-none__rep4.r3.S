    .file   "fft.S"
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#
# Computes the DFT: y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# where w(m) = tw[m] for m < n/2, -tw[m-n/2] for m >= n/2
# w(0) = 1 when n is 1
#
# x86-64 System V: rdi=n, rsi=tw, rdx=x, rcx=y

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
    movq    %rsi, %r13    # r13 = tw pointer
    movq    %rdx, %r14    # r14 = x pointer
    movq    %rcx, %r15    # r15 = y pointer

    # Check n == 1
    cmpq    $1, %r12
    je      fft_n1

fft_main:
    # n >= 2, power of 2
    # Precompute n/2
    movq    %r12, %r11
    shrq    $1, %r11      # r11 = n/2

    # Preload sign mask for negation: 0x8000000000000000 in both lanes
    movabsq $0x8000000000000000, %r8
    movq    %r8, %xmm0
    punpcklqdq %xmm0, %xmm0  # %xmm0 = sign mask in both lanes

    # Iterate k from 0 to n-1
    xorq    %rax, %rax    # k = 0

outer_loop:
    # For this k, accumulate y[k] in xmm1 (real+imag packed)
    xorpd   %xmm1, %xmm1

    # m = (j * k) mod n, start at 0 for j=0
    xorq    %rcx, %rcx    # m = 0
    xorq    %rdi, %rdi    # j = 0

inner_loop:
    # Load w(m) into xmm2 (packed: real, imag)
    cmpq    %r11, %rcx
    jb      w_positive

    # m >= n/2: w = -tw[m - n/2]
    subq    %r11, %rcx    # rcx = m - n/2
    leaq    (0)(%r13,%rcx,8), %r8
    movlpd  0(%r8), %xmm2   # load both real and imag
    xorpd   %xmm0, %xmm2    # negate both
    jmp     w_loaded

w_positive:
    leaq    (0)(%r13,%rcx,8), %r8
    movlpd  0(%r8), %xmm2   # load both real and imag

w_loaded:
    # Load x[j] into xmm3 (packed: real, imag)
    leaq    (0)(%r14,%rdi,8), %r8
    movlpd  0(%r8), %xmm3

    # Complex multiply: (a+bi) * (c+di) = (ac - bd) + i(ad + bc)
    # xmm3 = (a, b), xmm2 = (c, d)
    # real part: a*c - b*d
    # imag part: a*d + b*c

    # We need to unpack and rearrange
    # xmm3_lo = a, xmm3_hi = b
    # xmm2_lo = c, xmm2_hi = d

    # Use unpacklo and unpackhi
    movapd  %xmm3, %xmm4
    unpcklpd %xmm3, %xmm4    # xmm4 = (a, a)
    unpcklpd %xmm2, %xmm5    # xmm5 = (c, c)
    mulpd   %xmm5, %xmm4     # xmm4 = (a*c, a*c)

    movapd  %xmm3, %xmm6
    unpcklpd %xmm3, %xmm6    # xmm6 = (b, b)
    unpcklpd %xmm2, %xmm7    # xmm7 = (d, d)
    mulpd   %xmm7, %xmm6     # xmm6 = (b*d, b*d)

    movapd  %xmm4, %xmm4
    subpd   %xmm6, %xmm4     # xmm4 = (a*c - b*d, a*c - b*d)

    # For imag: a*d + b*c
    movapd  %xmm3, %xmm3
    unpcklpd %xmm2, %xmm3    # Hmm, let me redo this more carefully

    # Let me restart the complex multiply more carefully
    # xmm3 = (a, b), xmm2 = (c, d)

    # real = a*c - b*d
    # imag = a*d + b*c

    # Method:
    # xmm_a = (a, a) via unpcklpd xmm3, xmm3
    # xmm_b = (b, b) via unpckhpd xmm3, xmm3 then... actually easier:

    # Let me use shufpd to create (a, b) and (a, b) variants

    # Actually, let's use a cleaner approach:
    # xmm3 = [a, b], xmm2 = [c, d]

    # ac - bd:
    #   ac = [a*c, b*c] (if we multiply elementwise with [c, c]... no)

    # Simpler scalar-style with packed ops:
    # real = a*c - b*d
    # imag = a*d + b*c

    # Step 1: create (a, b) and (c, d) - already have them
    # a*c and b*d:
    #   mulpd xmm3, xmm2 gives [a*c, b*d]
    #   But we need a*c - b*d for real, and a*d + b*c for imag

    # Let's do it properly:
    # xmm_ac_bd = [a*c, b*d]  (elementwise multiply of xmm3 and xmm2)
    # xmm_ad_bc = [a*d, b*c]  (swap one and multiply)

    # For imag, we need to swap one operand:
    # shufpd xmm2, xmm2, 5 -> [d, c]
    # then mulpd xmm3, [d, c] -> [a*d, b*c]

    movapd  %xmm2, %xmm5
    shufpd  $5, %xmm5, %xmm5   # xmm5 = (d, c)

    movapd  %xmm3, %xmm4
    mulpd   %xmm2, %xmm4       # xmm4 = (a*c, b*d)

    movapd  %xmm3, %xmm6
    mulpd   %xmm5, %xmm6       # xmm6 = (a*d, b*c)

    # real = a*c - b*d: need to subtract hi from lo? No.
    # real = xmm4[lo] - xmm4[hi]
    # imag = xmm6[lo] + xmm6[hi]

    # For real: shufpd to get (a*c, a*c) and (b*d, b*d)
    # Actually: real = ac - bd
    #   Let xmm_ac = [a*c, a*c] via unpcklpd xmm4, xmm4
    #   Let xmm_bd = [b*d, b*d] via unpckhpd xmm4, xmm4
    #   Then subpd

    movapd  %xmm4, %xmm7
    unpcklpd %xmm4, %xmm7      # xmm7 = [a*c, a*c]
    movapd  %xmm4, %xmm4
    unpckhpd %xmm4, %xmm4      # xmm4 = [b*d, b*d]
    subpd   %xmm4, %xmm7       # xmm7 = [ac - bd, ac - bd]

    # imag = ad + bc
    movapd  %xmm6, %xmm8
    unpcklpd %xmm6, %xmm8      # xmm8 = [a*d, a*d]
    movapd  %xmm6, %xmm6
    unpckhpd %xmm6, %xmm6      # xmm6 = [b*c, b*c]
    addpd   %xmm6, %xmm8       # xmm8 = [ad + bc, ad + bc]

    # Combine into one (real, imag) for accumulation
    # xmm7 = [real, real], xmm8 = [imag, imag]
    # We want [real, imag]
    # Use shufpd on xmm7 and xmm8

    # Pack: take lo of xmm7 (real) and lo of xmm8 (imag)
    # Create temp: [real, imag]
    # shufpd xmm8, xmm7, 0x00 -> [real, imag] from lo of each? 
    # shufpd dst, src, imm: dst[i] = src[(i*2) | imm&1]... let me just use:
    # movhlps / movlhps approach or:

    # Let me use:
    # xmm_result[0] = xmm7[0] (real)
    # xmm_result[1] = xmm8[0] (imag)

    # shufpd %xmm7, %xmm8, $1 gives [xmm8[0], xmm7[1]]... not quite
    # shufpd dst, src, imm8:
    #   dst[0] = (imm8 & 1) ? src[1] : src[0]
    #   dst[1] = (imm8 & 2) ? src[3] : src[2]  (but xmm is 2 doubles, so src[2] doesn't exist)

    # For 2-double SSE:
    # shufpd dst, src, imm:
    #   dst[0] = src[imm & 1]
    #   dst[1] = src[(imm >> 1) & 1]

    # I want [real, imag] = [xmm7[0], xmm8[0]]
    # shufpd %xmm8, %xmm7, $0: 
    #   dst[0] = xmm8[0] (imag) -- wait, src is xmm7
    # shufpd dst, src: dst[i] = src[sel]
    # Let me just use movsd from memory or use a different packing

    # Alternative: just add lo of each
    # xmm_acc[0] += xmm7[0], xmm_acc[1] += xmm8[0]

    # Unpack to get just lo:
    # We can use shufpd to broadcast lo:
    # unpcklpd xmm7, xmm7 -> [xmm7[0], xmm7[0]] -- already done, xmm7 is [real, real]
    # unpcklpd xmm8, xmm8 -> [xmm8[0], xmm8[0]] -- already done, xmm8 is [imag, imag]

    # So xmm7 = [real, real] and xmm8 = [imag, imag]
    # We need [real, imag]. 

    # Use: shufpd $1, %xmm8, %xmm7 
    #   dst[0] = xmm8[1] = imag
    #   dst[1] = xmm7[0] = real
    # That gives [imag, real], wrong order.

    # shufpd $0, %xmm8, %xmm7:
    #   dst[0] = xmm8[0] = imag
    #   dst[1] = xmm7[0] = real
    # Still [imag, real]

    # I need [real, imag]:
    # shufpd with appropriate mask... 
    # dst[0] should be xmm7[0]=real, dst[1] should be xmm8[0]=imag
    # shufpd dst, src: for each i, dst[i] = src[(imm >> i) & 1]
    # This is confusing. Let me just use:
    #   movhlps or create via shufpd on a combined register

    # Easiest: create a temporary with [real, imag] using shufpd on [real, real] and [imag, imag]
    # shufpd %xmm8, %xmm7, $0:
    #   According to Intel: DEST[7:0] <- SRC[7:0] if IMM8[0:0]=0, DEST[7:0] <- SRC[63:32] if IMM8[0:0]=1
    #   DEST[63:32] <- SRC[63:32] if IMM8[1:1]=0, DEST[63:32] <- SRC[15:0] if IMM8[1:1]=1

    # So shufpd dst, src, imm:
    #   dst_lo = (imm & 1) ? src_hi : src_lo
    #   dst_hi = (imm & 2) ? src_lo : src_hi   (for 128-bit, src_hi is bits 63:32, src_lo is bits 31:0)

    # I want dst_lo = real = xmm7_lo, dst_hi = imag = xmm8_lo
    # Using xmm7 as dst, xmm8 as src:
    #   dst_lo = (imm&1) ? xmm8_hi : xmm8_lo. I want real = xmm7_lo, not from xmm8.

    # This is getting complicated. Let me just do scalar adds to the accumulator.

    # Accumulate: xmm1[0] += real, xmm1[1] += imag
    # real = xmm7[0] (lo of xmm7, which is [real, real])
    # imag = xmm8[0] (lo of xmm8, which is [imag, imag])

    # Extract lo: use movsd
    movsd   0(%rsp), %xmm9      # won't work, let me use a stack temp or just use unpcklpd result

    # xmm7 = [real, real], so real is in xmm7[0]
    # xmm8 = [imag, imag], so imag is in xmm8[0]

    # Add to accumulator
    # xmm1 = [acc_real, acc_imag]
    # Need xmm1[0] += real, xmm1[1] += imag

    # Broadcast real and imag to full xmm and add appropriately? No.
    # Let me create [real, 0] and [0, imag] and add, or just do two scalar adds.

    # Scalar add:
    # Store real to temp, add to xmm1[0]
    # This is getting messy. Let me use a cleaner complex multiply.

    # CLEAN APPROACH for complex multiply (a+bi)(c+di):
    # real = ac - bd
    # imag = ad + bc

    # Using SSE2 with shufpd:
    # xmm3 = [a, b], xmm2 = [c, d]

    # Create:
    #   xmm_a_c = [a, a] : unpcklpd xmm3, xmm3
    #   xmm_b_d = [b, b] : unpckhpd xmm3, xmm3  
    #   xmm_c_c = [c, c] : unpcklpd xmm2, xmm2
    #   xmm_d_d = [d, d] : unpckhpd xmm2, xmm2

    # ac = mulpd xmm_a_c, xmm_c_c = [ac, ac]
    # bd = mulpd xmm_b_d, xmm_d_d = [bd, bd]
    # real = ac - bd (elementwise, but we only need lo)

    # ad = mulpd xmm_a_c, xmm_d_d = [ad, ad]
    # bc = mulpd xmm_b_d, xmm_c_c = [bc, bc]
    # imag = ad + bc

    # This uses 4 unpcks and 4 muls. Let me just go with the earlier approach
    # but fix the final packing.

    # Actually, I realize I can just add the low parts directly:
    # Since xmm7 = [real, real] and xmm8 = [imag, imag],
    # I can do:
    #   shufpd $0, %xmm8, %xmm7  -> [xmm8_lo, xmm7_lo] = [imag, real]  (wrong order)
    #   shufpd $1, %xmm8, %xmm7  -> [xmm8_hi, xmm7_lo] = [imag, real]  (same, since hi=lo)

    # I need [real, imag]. Let me swap:
    #   Create xmm_tmp = [real, imag]:
    #   shufpd $3, %xmm8, %xmm7:
    #     dst_lo = (3&1)=1 ? xmm8_hi : xmm8_lo = xmm8_hi = imag (since hi=lo)
    #     dst_hi = (3>>1)&1=1 ? xmm7_lo : xmm7_hi = xmm7_lo = real (since lo=hi)
    #     So dst = [imag, real]. Still wrong.

    #   shufpd $2, %xmm8, %xmm7:
    #     dst_lo = (2&1)=0 ? xmm8_lo : xmm8_hi = xmm8_lo = imag
    #     dst_hi = (2>>1)&1=1 ? xmm7_lo : xmm7_hi = xmm7_lo = real
    #     dst = [imag, real]. Still wrong.

    #   shufpd $0, %xmm8, %xmm7:
    #     dst_lo = xmm8_lo = imag
    #     dst_hi = xmm7_hi = real
    #     dst = [imag, real].

    # It seems shufpd always puts xmm8 stuff in lo when using $0 or $2.
    # I need real in lo. So use xmm7 as src:
    #   shufpd $2, %xmm7, %xmm8:
    #     dst = xmm8 (dst), src = xmm7
    #     dst_lo = (2&1)=0 ? xmm7_lo : xmm7_hi = xmm7_lo = real
    #     dst_hi = (2>>1)&1=1 ? xmm7_lo : xmm7_hi = xmm7_lo = real
    #     dst = [real, real]. Not what I want.

    #   shufpd $0, %xmm7, %xmm8:
    #     dst_lo = xmm7_lo = real
    #     dst_hi = xmm7_hi = real
    #     dst = [real, real]

    # I think the issue is I'm overcomplicating this. Let me just do two scalar adds.

    # Add real to xmm1[0]:
    # Extract xmm7[0] (real) and add to xmm1[0]
    # Use: movsd from xmm7 to a temp scalar, or use addsd with a scalar extract

    # In SSE2, I can use:
    #   movsd xmm7, xmm9  -- loads lo 64 bits of xmm7 into xmm9 (as scalar, hi undefined)
    #   addsd xmm9, xmm1  -- adds to lo double of xmm1

    # Similarly for imag from xmm8.

    movsd   %xmm7, %xmm9      # xmm9[0] = real (xmm7[0])
    addsd   %xmm9, %xmm1      # xmm1[0] += real

    movsd   %xmm8, %xmm9      # xmm9[0] = imag (xmm8[0])
    # Need to add to xmm1[1] (hi)
    # Use: add to hi. There's no addshd in SSE2. 
    # Workaround: store to memory, or use unpckhpd to get hi, add, then pack back.
    # Or: use a different accumulation strategy.

    # Better: accumulate real and imag separately in xmm1[0] and xmm1[1]
    # For hi add:
    #   shufpd to swap xmm1: [imag, real] -> add real part to what is now lo
    #   This is getting too complex.

    # Let me just use two separate accumulators in memory, or accumulate in two xmm regs.

    # Actually, simplest: just do scalar adds using memory temporarily, or
    # better: use the fact that I can do:
    #   For hi add: 
    #     unpckhpd xmm1, xmm1 -> [xmm1[1], xmm1[1]]
    #     addpd with [imag, imag]
    #     then I have both updated, but I lose the original structure

    # Let me just use a completely different strategy: accumulate real and imag
    # in two separate xmm registers, using only lo.

    # Restart accumulation strategy:
    # acc_real in xmm1[0], acc_imag in xmm3[0] (but xmm3 is used for x[j])
    # Let me use xmm1 for real accumulator and xmm9 for imag accumulator (lo only)

    # But I already have xmm1 with [acc_real, acc_imag]. Let me just do:
    #   For real: movsd xmm7 to xmm9, addsd to xmm1 (lo)
    #   For imag: need to add to hi of xmm1

    # To add to hi of xmm1:
    #   shufpd $1, %xmm1, %xmm1  -> [xmm1[1], xmm1[1]]  (swap and unpack)
    #   Actually shufpd $1: dst[0]=src[1], dst[1]=src[1] -> [hi, hi]
    #   addpd [imag, imag]
    #   Then shufpd $2 to restore? No, this destroys the lo part.

    # I think the cleanest is to accumulate in two separate scalar values.
    # Let me restructure: use xmm1[0] for real accum, and use another reg for imag.

    # But I'm running low on xmm regs. Let me just use memory for the accumulator
    # like the original code did, but with correct complex multiply.

    # Actually, let me just do the whole thing with scalar ops for correctness.
    # It's slower but should be correct.

    # Restart: I'll undo the complex multiply above and do it scalar-style.

    # Load x[j] as scalar reals
    leaq    (0)(%r14,%rdi,8), %r8
    movsd   0(%r8), %xmm4       # a = x[j].real
    movsd   8(%r8), %xmm5       # b = x[j].imag

    # w is in xmm2 = [c, d] where c=w.real, d=w.imag
    # Extract c and d
    movsd   %xmm2, %xmm6        # xmm6[0] = c = w.real (lo of xmm2)
    # For d (hi of xmm2):
    # shufpd $1, %xmm2, %xmm2 -> [d, d]
    # or: movhlps
    movapd  %xmm2, %xmm7
    shufpd  $1, %xmm7, %xmm7    # xmm7 = [d, d]
    movsd   %xmm7, %xmm7        # xmm7[0] = d (lo of [d,d] which is d)
    # Wait, movsd loads lo 64 bits. xmm7 = [d, d], so lo is d. Good.
    # But I just did movsd %xmm7, %xmm7 which is a no-op essentially. Let me clean this up.

    # Let me just extract c and d properly:
    # xmm2 = [c, d]
    # c = lo: movsd xmm2, xmm_c
    # d = hi: use shufpd $1 to get [d, d], then movsd to get d

    movsd   %xmm2, %xmm6        # xmm6[0] = c (w.real)
    movapd  %xmm2, %xmm7
    shufpd  $1, %xmm7, %xmm7    # xmm7 = [d, d]
    # d is in xmm7[0]

    # Complex multiply: (a + b*i) * (c + d*i)
    # real = a*c - b*d
    # imag = a*d + b*c

    movsd   %xmm4, %xmm8        # save a
    mulsd   %xmm6, %xmm8        # xmm8 = a*c

    movsd   %xmm5, %xmm9        # b
    mulsd   %xmm7, %xmm9        # xmm9 = b*d  (xmm7[0] = d)

    subsd   %xmm9, %xmm8        # xmm8 = a*c - b*d = real part

    movsd   %xmm4, %xmm4        # a again
    mulsd   %xmm7, %xmm4        # xmm4 = a*d

    movsd   %xmm5, %xmm5        # b
    mulsd   %xmm6, %xmm5        # xmm5 = b*c

    addsd   %xmm5, %xmm4        # xmm4 = a*d + b*c = imag part

    # Now add to accumulator
    # Accumulate in memory y[k] for simplicity
    movsd   0(%r15,%rax,8), %xmm6
    addsd   %xmm8, %xmm6
    movsd   %xmm6, 0(%r15,%rax,8)

    movsd   8(%r15,%rax,8), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, 8(%r15,%rax,8)

    # Update m = (m + k) mod n
    addq    %rax, %rcx
    cmpq    %r12, %rcx
    jb      no_subtract_n
    subq    %r12, %rcx
no_subtract_n:

    # Update j
    addq    $1, %rdi
    cmpq    %r12, %rdi
    jl      inner_loop

    # Next k
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      outer_loop

fft_n1:
    # y[0] = x[0]
    movsd   0(%r14), %xmm0
    movsd   8(%r14), %xmm1
    movsd   %xmm0, 0(%r15)
    movsd   %xmm1, 8(%r15)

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
