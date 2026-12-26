    .file   "fft.S"
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# 
# Computes the DFT: y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# where w(m) = tw[m] for m < n/2, -tw[m-n/2] for m >= n/2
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
    # We'll iterate over k (0 to n-1), and for each k compute y[k]
    # using the twiddle factors.
    #
    # Key insight: For a fixed k, as j goes from 0 to n-1,
    # the index m = (j*k) mod n cycles through values.
    # The w(m) values are periodic with period n/gcd(k,n).
    #
    # We'll use a different approach: precompute nothing, but
    # use the fact that consecutive j values have m values that
    # advance by k mod n each step.
    #
    # For efficiency, we process the inner loop by tracking m directly.
    
    # Precompute constants
    movq    %r12, %r10
    decq    %r10          # r10 = n - 1 (for mod n)
    movq    %r12, %r11
    shrq    $1, %r11      # r11 = n/2
    
    # We'll iterate k from 0 to n-1
    xorq    %rax, %rax    # k = 0

outer_loop:
    # For this k, initialize y[k] to 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15,%rax,8)
    movsd   %xmm0, 8(%r15,%rax,8)
    
    # Inner loop: iterate j from 0 to n-1
    # Track m = (j*k) mod n. When j=0, m=0. Each step, m = (m+k) mod n.
    xorq    %rcx, %rcx    # m = 0
    xorq    %rdi, %rdi    # j = 0
    
inner_loop:
    # Load w(m)
    # If m < n/2: w = tw[m]
    # If m >= n/2: w = -tw[m - n/2]
    cmpq    %r11, %rcx
    jb      w_is_positive
    
    # m >= n/2
    subq    %r11, %rcx    # rcx = m - n/2
    leaq    (0)(%r13,%rcx,8), %r8
    movsd   0(%r8), %xmm2   # tw[m-n/2].real
    movsd   8(%r8), %xmm3   # tw[m-n/2].imag
    # Negate
    xorpd   %xmm4, %xmm4
    xorpd   %xmm4, %xmm4    # This doesn't work, let me use a proper negation
    
    # Actually, negate using subtraction from 0
    movapd  %xmm2, %xmm4
    movapd  %xmm3, %xmm5
    xorpd   %xmm4, %xmm4
    xorpd   %xmm5, %xmm5
    # That still doesn't negate. Let's use:
    # xmm = -xmm can be done with: andpd with sign mask, or sub from 0
    
    # Simpler: use a sign flip mask
    # Let me just multiply by -1.0 stored in a register
    # Or: use the trick of flipping the sign bit
    
    # Let me use a different approach: load and then apply sign
    # For now, let's use a constant
    
    # I'll pre-load -1.0 into xmm6 at the start
    # But we didn't do that. Let's do it now.
    
    # Actually, let me restructure: load -1.0 once before the outer loop
    
    # For now, negate by XORing with the sign bit
    # Sign bit for double is 0x8000000000000000
    movabsq $0x8000000000000000, %r8
    movq    %r8, %xmm4
    xorpd   %xmm4, %xmm2    # Negate real part
    xorpd   %xmm4, %xmm3    # Negate imag part
    
    jmp     w_loaded
    
w_is_positive:
    leaq    (0)(%r13,%rcx,8), %r8
    movsd   0(%r8), %xmm2   # tw[m].real
    movsd   8(%r8), %xmm3   # tw[m].imag

w_loaded:
    # Load x[j]
    leaq    (0)(%r14,%rdi,8), %r8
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
    
    mulsd   %xmm2, %xmm5    # xmm5 = b*c
    
    addsd   %xmm5, %xmm0    # xmm0 = a*d + b*c (imag part)
    
    # Add to accumulator in memory y[k]
    movsd   0(%r15,%rax,8), %xmm1
    addsd   %xmm7, %xmm1
    movsd   %xmm1, 0(%r15,%rax,8)
    
    movsd   8(%r15,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r15,%rax,8)
    
    # Update m = (m + k) mod n
    addq    %rax, %rcx      # rcx = m + k
    # If rcx >= n, subtract n. Since k < n and m < n, m+k < 2n, so at most one subtraction.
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
