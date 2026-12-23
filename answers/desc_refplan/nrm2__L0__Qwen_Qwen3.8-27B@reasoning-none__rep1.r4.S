# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Export: double nrm2(long n, const double *x)
#
# Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]) using AVX (256-bit) vector
# squaring + scalar tail, returning the result in xmm0.
#
# System V ABI:
#   rdi = n
#   rsi = x
#   result in xmm0
#
# n >= 1.

.text
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # We will use:
    #   rcx = loop index i (for vector part, stepping by 4)
    #   rax = n & -4 (largest multiple of 4 <= n, 0 if n < 4)
    #   ymm0 = vector accumulator of squares
    #   ymm1 = temporary for loading
    #   xmm0 = final scalar accumulator / result
    #   xmm1 = temporary

    # Clear the vector accumulator
    vpxor ymm0, ymm0, ymm0

    # Compute rax = n & -4 (i.e., n rounded down to multiple of 4)
    mov rax, rdi
    and rax, $-4

    # Vector loop: process 4 doubles at a time while i < rax
    # i is in rcx, starting at 0
    mov rcx, $0

    # If rax == 0, skip the vector loop
    test rax, rax
    jz 1f

.Lvector_loop:
    # Load 4 doubles from x + rcx*8
    # rcx is element index, byte offset = rcx * 8
    lea rdx, [rsi + rcx*8]
    vmovupd ymm1, [rdx]
    vmulpd ymm1, ymm1, ymm1
    vaddpd ymm0, ymm0, ymm1
    add rcx, $4
    cmp rcx, rax
    jl .Lvector_loop

1:
    # Reduce ymm0 (256-bit) into a single scalar
    # ymm0 contains [s0, s1, s2, s3] as four doubles
    # We need s0 + s1 + s2 + s3

    # Extract both 128-bit halves
    vextractf128 xmm1, ymm0, 1   # upper 128 = [s2, s3]
    vmovdqu xmm0, ymm0            # lower 128 = [s0, s1]
    
    # Add the two halves: [s0+s2, s1+s3]
    addpd xmm0, xmm1
    
    # Horizontal add: [s0+s2+s1+s3, ...]
    haddpd xmm0, xmm0, xmm0
    
    # Now xmm0[0] = sum of squares from vector part

    # Add the scalar tail: for i = rax (which is n & -4) to n-1
    mov rcx, rax
    
    # If rcx >= rdi, skip scalar loop
    cmp rcx, rdi
    jae 2f

.Lscalar_loop:
    # Load x[rcx]
    lea rdx, [rsi + rcx*8]
    vmovsd xmm1, [rdx]
    vmulsd xmm1, xmm1, xmm1
    addsd xmm0, xmm0, xmm1
    add rcx, $1
    cmp rcx, rdi
    jl .Lscalar_loop

2:
    # Take square root
    vsqrtsd xmm0, xmm0, xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
