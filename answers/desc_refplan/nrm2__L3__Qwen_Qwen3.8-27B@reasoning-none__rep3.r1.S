# nrm2: compute Euclidean norm (length) of a vector of doubles
# double nrm2(long n, const double *x)
#
# System V ABI:
#   rdi = n
#   rsi = x (pointer to double array)
#   xmm0 = return value

    .globl nrm2
    .type nrm2, @function

nrm2:
    # Save nothing; we only use caller-saved registers.
    # n is in rdi, x is in rsi.
    
    # Initialize vector accumulator to zero
    vpxor ymm0, ymm0, ymm0
    
    # Save n and x
    movq rax, rdi       # rax = n
    movq r11, rsi       # r11 = x (using r11 instead of rbx to avoid issues)
    
    # Compute number of vector iterations (n / 4)
    # We'll handle the remainder with scalar code
    
    # Get the count of full 4-element groups
    movq rcx, rax
    shrq rcx, 2         # rcx = n / 4
    andq rax, $3        # rax = n % 4 (remaining elements)
    
    # Vector loop: process 4 doubles at a time
    # r10 = base pointer to current position
    movq r10, r11
    
vec_loop:
    jz vec_done
    # Load 4 doubles
    vmovupd ymm1, (r10)
    # Square each element
    vmulpd ymm1, ymm1, ymm1
    # Add to accumulator
    vaddpd ymm0, ymm0, ymm1
    # Advance pointer by 32 bytes (4 * 8)
    addq r10, $32
    decq rcx
    jmp vec_loop

vec_done:
    # Now reduce ymm0 to a scalar
    # Move upper 128 bits to a temporary and add
    vextractf128 xmm1, ymm0, $1
    vaddpd xmm0, xmm0, xmm1
    
    # Now xmm0 has 2 doubles; add them
    # Get the upper double of xmm0
    vextractf128 xmm1, xmm0, $1
    vaddsd xmm0, xmm0, xmm1
    
    # Process remaining scalar elements (rax of them)
    # r10 already points to x + 4*(n/4)*8 = x + (n - n%4)*8
    # rax = n % 4
    movq rcx, rax
    
scalar_loop:
    jz scalar_done
    vmovsd xmm1, (r10)
    vmulsd xmm1, xmm1, xmm1
    vaddsd xmm0, xmm0, xmm1
    addq r10, $8
    decq rcx
    jmp scalar_loop

scalar_done:
    # Take square root
    vsqrtsd xmm0, xmm0, xmm0
    
    # Clean up AVX state
    vzeroupper
    
    ret

    .size nrm2, .-nrm2
