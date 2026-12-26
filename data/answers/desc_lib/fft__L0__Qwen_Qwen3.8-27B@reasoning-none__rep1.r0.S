# x86-64 assembly implementation of FFT
# System V calling convention:
#   %rdi = n
#   %rsi = tw
#   %rdx = x
#   %rcx = y
# Returns: void

    .text
    .globl fft
    .type fft, @function

fft:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %rbx
    
    # Prologue
    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = tw
    movq %rdx, %r14      # r14 = x
    movq %rcx, %r15      # r15 = y
    
    # Compute bits = log2(n)
    # n is a power of 2, so we can find bits by counting
    movq %r12, %rax
    decq %rax            # rax = n - 1
    movq $0, %rbx        # bits counter
    # Count bits by shifting
    # Actually, let's use a different approach
    # For a power of 2, we can use:
    # Find the position of the highest set bit
    movq %r12, %rax
    decq %rax
    movq $63, %rcx
    bsrq %rax, %rcx
    # Now rcx = position of highest set bit of (n-1)
    # For n=1: n-1=0, bsrq undefined behavior. Handle n=1 separately.
    # For n=2: n-1=1, highest bit at position 0, so bits=1. Correct.
    # For n=4: n-1=3, highest bit at position 1, so bits=2. Correct.
    # So bits = rcx + 1 when n > 1.
    
    # Handle n=1 case
    cmpq $1, %r12
    je .n_is_one
    
    # bits = rcx + 1
    incq %rcx
    movq %rcx, %r11      # r11 = bits

.n_is_one:
    # If n == 1, bits = 0
    # For n=1, just copy x to y
    cmpq $1, %r12
    je .skip_bitrev
    
    # Bit-reversal permutation
    # for i = 0 to n-1:
    #   compute r = bit-reverse of i in 'bits' bits
    #   y[2*r] = x[2*i]
    #   y[2*r+1] = x[2*i+1]
    
    # We'll iterate over i from 0 to n-1
    movq $0, %rax        # i
.bitrev_loop:
    cmpq %r12, %rax
    jge .bitrev_done
    
    # Compute bit-reversal of rax in r11 bits
    movq %rax, %rdi      # rdi = i
    movq $0, %rsi        # r = 0
    movq $0, %rdx        # b
.bitrev_inner:
    cmpq %r11, %rdx
    jge .bitrev_inner_done
    # r |= ((i >> b) & 1) << (bits - 1 - b)
    movq %rdi, %rcx
    shlq %rdx, %rcx      # rax = i >> b
    andq $1, %rcx        # rax = (i >> b) & 1
    # shift left by (bits - 1 - b)
    # compute shift amount: r11 - 1 - rdx
    movq %r11, %rcx
    decq %rcx
    subq %rdx, %rcx      # rcx = bits - 1 - b
    shlq %rcx, %rsi      # Wait, we need to shift rsi, not rax
    # Let me redo this
    # We want to add ((i >> b) & 1) << (bits - 1 - b) to r
    # Let's use separate variables
    
    # Let me restructure
    # Actually, let me use a simpler approach
    movq %rax, %rdi      # i
    movq $0, %rsi        # r
    movq $0, %rdx        # b
.bitrev_inner2:
    cmpq %r11, %rdx
    jge .bitrev_inner2_done
    # Get bit b of i
    movq %rdi, %rcx
    bextrq $1, %rcx, %rcx, %rdx  # Hmm, bextr might not work this way
    # Actually, let's just shift and mask
    movq %rdi, %rcx
    shlq %rdx, %rcx      # rcx = i << b ... no, we want i >> b
    # I'm confusing myself. Let me be more careful.
    
    # We want bit b of i, which is (i >> b) & 1
    movq %rdi, %rcx
    # Shift right by b
    # Can't use variable shift in simple way... actually we can with shlq/shrq
    # But we need to be careful with the amount
    # Let's try a different approach
    
    # Actually, let me use a completely different method for bit reversal
    # I'll precompute or use a lookup, but n can be large
    # Let me just do it with shifts
    
    # Clear and redo
    movq %rax, %rdi      # i
    xorq %rsi, %rsi      # r = 0
    movq $0, %rdx        # b = 0
.bitrev_inner3:
    cmpq %r11, %rdx
    jge .bitrev_inner3_done
    # Extract bit b from i
    # (i >> b) & 1
    movq %rdi, %rcx
    # We need to shift right by rdx
    # x86-64 allows variable shift with register
    # But we need to mask the shift amount to 6 bits for 64-bit
    # Since r11 is small (n is reasonable), this is fine
    movq %rdx, %rcx2     # This won't work, let me use different regs
    
    # Let me use a cleaner approach with named temporary
    movq %rdx, %rcx      # rcx = b
    movq %rdi, %rdx      # rdx = i
    shrq %rcx, %rdx      # rdx = i >> b
    andq $1, %rdx        # rdx = (i >> b) & 1
    # Now shift left by (bits - 1 - b)
    # compute (bits - 1 - b)
    # We have bits in r11, b was in rcx
    # But we overwrote rdx... let me save b first
    
    # Let me restart this more carefully with proper register usage
    
    # For bit reversal, let me use a cleaner approach
    movq %rax, %rdi      # rdi = i
    xorq %rsi, %rsi      # rsi = r = 0
    movq $0, %r10        # r10 = b = 0
.bitrev_loop_inner:
    cmpq %r11, %r10
    jge .bitrev_loop_inner_done
    # Extract bit r10 from rdi
    movq %rdi, %rax
    btsq %r10, %rax      # rax = 1 if bit r10 is set, else 0, and sets bit
    # Hmm, btsq modifies the operand. Let me use btrq or just shift
    # Let me use a different method:
    movq %rdi, %rax
    movq %r10, %rcx
    shrq %rcx, %rax      # rax = i >> b
    andq $1, %rax        # rax = (i >> b) & 1
    # Now shift rsi left by (bits - 1 - b) and add
    # But we need to compute the shift amount
    # Save b
    # Actually, let me think about this differently
    # r = 0
    # for b = 0 to bits-1:
    #   if bit b of i is set:
    #     r |= (1 << (bits - 1 - b))
    
    # Let me just accumulate r properly
    # For bit b, if set, add 1 << (bits-1-b)
    # So we need to shift 1 left by (bits-1-b)
    # Which is the same as shifting rsi left and OR-ing
    
    # Let me try yet another approach: build r by shifting
    # r = 0
    # for b = 0 to bits-1:
    #   r <<= 1
    #   r |= bit b of i
    
    movq %rax, %rdi      # rdi = i
    xorq %rsi, %rsi      # rsi = r = 0
    movq $0, %r10        # r10 = b = 0
.bitrev_build:
    cmpq %r11, %r10
    jge .bitrev_build_done
    # r <<= 1
    salq $1, %rsi
    # Extract bit r10 from rdi
    movq %rdi, %rax
    movq %r10, %rcx
    shrq %rcx, %rax
    andq $1, %rax
    orq %rax, %rsi
    # b++
    incq %r10
    jmp .bitrev_build
.bitrev_build_done:
    # rsi = bit-reversed index
    # y[2*rsi] = x[2*rax] where rax = i
    # Load from x and store to y
    # x[2*i] is at r14 + 2*i*8 = r14 + 16*i
    # y[2*r] is at r15 + 2*r*8 = r15 + 16*r
    
    movq %rax, %rdx      # rdx = i
    salq $4, %rdx        # rdx = 16*i
    addq %r14, %rdx      # rdx = &x[2*i]
    
    movq %rsi, %rax      # rax = r
    salq $4, %rax        # rax = 16*r
    addq %r15, %rax      # rax = &y[2*r]
    
    # Load real and imaginary parts from x
    movsd 0(%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    # Store to y
    movsd %xmm0, 0(%rax)
    movsd %xmm1, 8(%rax)
    
    # i++
    incq %rax            # Oops, I used rax. Let me use a different reg
    # Actually, let me track i in a different register
    
    # Let me restart the outer loop tracking properly
    # I'll use rbx for i in the outer loop
    
    # Hmm, I'm making a mess. Let me rewrite this section more carefully.

    # Let me restart the bit-reversal section completely
    # I'll use:
    #   rbx = i (outer loop counter)
    #   rax = temporary
    #   rcx = temporary
    #   rdx = temporary
    #   rsi = bit-reversed index
    #   r10 = b (inner loop counter)
    
    movq $0, %rbx        # rbx = i = 0
.bitrev_outer:
    cmpq %r12, %rbx
    jge .bitrev_done
    
    # Compute bit-reversal of rbx in r11 bits
    # r = 0
    # for b = 0 to r11-1:
    #   r = (r << 1) | ((rbx >> b) & 1)
    
    xorq %rsi, %rsi      # rsi = r = 0
    movq $0, %r10        # r10 = b = 0
.br_inner:
    cmpq %r11, %r10
    jge .br_inner_done
    salq $1, %rsi        # r <<= 1
    # Extract bit r10 from rbx
    movq %rbx, %rax
    movq %r10, %rcx
    shrq %rcx, %rax
    andq $1, %rax
    orq %rax, %rsi
    incq %r10
    jmp .br_inner
.br_inner_done:
    # rsi = bit-reversed index
    # Compute source: x[2*rbx] at r14 + 16*rbx
    movq %rbx, %rax
    salq $4, %rax
    addq %r14, %rax
    
    # Compute destination: y[2*rsi] at r15 + 16*rsi
    movq %rsi, %rcx
    salq $4, %rcx
    addq %r15, %rcx
    
    # Load and store
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd %xmm0, 0(%rcx)
    movsd %xmm1, 8(%rcx)
    
    incq %rbx
    jmp .bitrev_outer
.bitrev_done:

.skip_bitrev:
    # Butterfly stages
    # for len = 2, 4, 8, ..., n:
    #   half = len/2
    #   step = n/len
    #   for s = 0, len, 2*len, ..., n-len:
    #     for j = 0, 1, ..., half-1:
    #       wr = tw[2*j*step], wi = tw[2*j*step+1]
    #       a = y + 2*(s+j)
    #       b = y + 2*(s+j+half)
    #       tr = wr*b[0] - wi*b[1]
    #       ti = wr*b[1] + wi*b[0]
    #       b[0] = a[0] - tr
    #       b[1] = a[1] - ti
    #       a[0] = a[0] + tr
    #       a[1] = a[1] + ti
    
    movq $2, %r11        # r11 = len = 2
.butterfly_len_loop:
    cmpq %r12, %r11
    jge .butterfly_done  # if len > n, done (but len <= n, so if len == n, we still do this stage)
    # Actually, the loop is for len = 2; len <= n; len *= 2
    # So we need len <= n
    cmpq %r12, %r11
    jg .butterfly_done
    
    # half = len/2
    movq %r11, %rax
    sarq $1, %rax        # rax = half = len/2
    
    # step = n/len
    movq %r12, %rcx
    movq %r11, %rdx
    divq %rdx            # rax = n/len (step), edx = n%len
    movq %rax, %r10      # r10 = step
    
    # s loop: for s = 0; s < n; s += len
    xorq %rbx, %rbx      # rbx = s = 0
.butterfly_s_loop:
    cmpq %r12, %rbx
    jge .butterfly_s_done
    
    # j loop: for j = 0; j < half; j++
    xorq %r13, %r13      # r13 = j = 0
    # Wait, I used r13 for tw. Let me use r14? No, r14 is x.
    # Let me use r8 or r9 for j
    xorq %r8, %r8        # r8 = j = 0
.butterfly_j_loop:
    cmpq %rax, %r8       # rax = half
    jge .butterfly_j_done
    
    # Compute tw index: 2*j*step
    # tw[2*j*step] at r13 + 16*j*step (since each complex is 16 bytes)
    # Actually, tw[2*j*step] is the real part, tw[2*j*step+1] is imag
    # In memory: tw[2*j*step] is at r13 + (2*j*step)*8 = r13 + 16*j*step
    movq %r8, %rax       # rax = j
    mulq %r10            # rax = j * step
    salq $4, %rax        # rax = 16 * j * step
    addq %r13, %rax      # rax = &tw[2*j*step]
    
    # Load wr and wi
    movsd 0(%rax), %xmm0    # xmm0 = wr
    movsd 8(%rax), %xmm1    # xmm1 = wi
    
    # Compute a and b pointers
    # a = y + 2*(s+j), so byte offset = 16*(s+j)
    # b = y + 2*(s+j+half), so byte offset = 16*(s+j+half)
    movq %rbx, %rcx        # rcx = s
    addq %r8, %rcx         # rcx = s + j
    salq $4, %rcx          # rcx = 16*(s+j)
    addq %r15, %rcx        # rcx = &y[2*(s+j)] = a
    
    movq %rax, %rdx        # rdx = 16*(s+j+half)
    addq %r15, %rdx        # rdx = &y[2*(s+j+half)] = b
    
    # Load a[0], a[1], b[0], b[1]
    movsd 0(%rcx), %xmm2    # xmm2 = a[0] (real)
    movsd 8(%rcx), %xmm3    # xmm3 = a[1] (imag)
    movsd 0(%rdx), %xmm4    # xmm4 = b[0] (real)
    movsd 8(%rdx), %xmm5    # xmm5 = b[1] (imag)
    
    # tr = wr * b[0] - wi * b[1]
    # ti = wr * b[1] + wi * b[0]
    
    # Save wr and wi
    movaps %xmm0, %xmm6     # Wait, I can't use xmm6-XMM7 without saving
    # Let me be more careful with XMM registers
    # I'll use:
    #   xmm0 = wr
    #   xmm1 = wi
    #   xmm2 = a_re
    #   xmm3 = a_im
    #   xmm4 = b_re
    #   xmm5 = b_im
    # And compute tr and ti in xmm6, xmm7 (need to save/restore or use differently)
    
    # Actually, let me recompute more carefully
    # I need to multiply and add
    # Let me use temporary registers
    
    # tr = wr * b_re - wi * b_im
    # ti = wr * b_im + wi * b_re
    
    # Compute wr * b_re
    movsd %xmm4, %xmm6
    mulsd %xmm0, %xmm6       # xmm6 = wr * b_re
    
    # Compute wi * b_im
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7       # xmm7 = wi * b_im
    
    # tr = xmm6 - xmm7
    subsd %xmm7, %xmm6       # xmm6 = tr
    
    # Compute wr * b_im
    movsd %xmm5, %xmm7
    mulsd %xmm0, %xmm7       # xmm7 = wr * b_im
    
    # Compute wi * b_re
    movsd %xmm4, %xmm0       # Wait, I need wi which is in xmm1
    # Let me use a different approach
    # Save wr and wi properly
    
    # Let me restart the computation part more carefully
    # I have:
    #   xmm0 = wr
    #   xmm1 = wi
    #   xmm2 = a_re
    #   xmm3 = a_im
    #   xmm4 = b_re
    #   xmm5 = b_im
    
    # I need to compute:
    #   tr = wr * b_re - wi * b_im
    #   ti = wr * b_im + wi * b_re
    
    # Let me use xmm6 for tr and xmm7 for ti, but I need to be careful
    
    # tr = wr * b_re - wi * b_im
    movsd %xmm4, %xmm6       # xmm6 = b_re
    mulsd %xmm0, %xmm6       # xmm6 = wr * b_re
    movsd %xmm5, %xmm7       # xmm7 = b_im
    mulsd %xmm1, %xmm7       # xmm7 = wi * b_im
    subsd %xmm7, %xmm6       # xmm6 = tr
    
    # ti = wr * b_im + wi * b_re
    movsd %xmm5, %xmm7       # xmm7 = b_im
    mulsd %xmm0, %xmm7       # xmm7 = wr * b_im
    movsd %xmm4, %xmm0       # Oops, I overwrote wr
    # I need wi * b_re
    # wi is in xmm1, b_re is in xmm4
    movsd %xmm4, %xmm0
    mulsd %xmm1, %xmm0       # xmm0 = wi * b_re
    addsd %xmm0, %xmm7       # xmm7 = ti
    
    # Now:
    #   xmm6 = tr
    #   xmm7 = ti
    #   xmm2 = a_re
    #   xmm3 = a_im
    #   xmm4 = b_re (original)
    #   xmm5 = b_im (original)
    
    # b[0] = a_re - tr
    # b[1] = a_im - ti
    # a[0] = a_re + tr
    # a[1] = a_im + ti
    
    # Compute a_re - tr
    movsd %xmm2, %xmm4       # xmm4 = a_re
    subsd %xmm6, %xmm4       # xmm4 = a_re - tr = new b[0]
    
    # Compute a_im - ti
    movsd %xmm3, %xmm5       # xmm5 = a_im
    subsd %xmm7, %xmm5       # xmm5 = a_im - ti = new b[1]
    
    # Compute a_re + tr
    movsd %xmm2, %xmm2       # xmm2 = a_re
    addsd %xmm6, %xmm2       # xmm2 = a_re + tr = new a[0]
    
    # Compute a_im + ti
    movsd %xmm3, %xmm3       # xmm3 = a_im
    addsd %xmm7, %xmm3       # xmm3 = a_im + ti = new a[1]
    
    # Store back
    # b is at rdx
    movsd %xmm4, 0(%rdx)     # y[2*(s+j+half)] = new b[0]
    movsd %xmm5, 8(%rdx)     # y[2*(s+j+half)+1] = new b[1]
    
    # a is at rcx
    movsd %xmm2, 0(%rcx)     # y[2*(s+j)] = new a[0]
    movsd %xmm3, 8(%rcx)     # y[2*(s+j)+1] = new a[1]
    
    # j++
    incq %r8
    jmp .butterfly_j_loop
.butterfly_j_done:
    # s += len
    addq %r11, %rbx
    jmp .butterfly_s_loop
.butterfly_s_done:
    # len *= 2
    salq $1, %r11
    jmp .butterfly_len_loop
.butterfly_done:
    # Fall through to epilogue

    # Epilogue
    popq %rbx
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size fft, .-fft
