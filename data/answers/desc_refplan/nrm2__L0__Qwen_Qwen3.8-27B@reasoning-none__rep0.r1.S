    .file   "nrm2.s"
    .globl  nrm2
    .type   nrm2, @function

    .text
    .p2align 4

nrm2:
    # rdi = n, rsi = x
    push    %rbx
    mov     %rdi, %rbx          # rbx = n (callee-saved, we save it)
    
    # rax = n >> 2 (number of 4-element groups)
    mov     %rbx, %rax
    shr     $2, %rax
    
    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0
    
    # rsi already points to x
    # Vector loop: process 4 doubles per iteration, rax times
    
1:  test    %rax, %rax
    jz      2f
    
    vmovupd %ymm1, (%rsi)       # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1 # square each
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    
    addq    $32, %rsi           # advance pointer by 4*8 = 32
    decq    %rax
    jmp     1b
    
2:  # Reduce ymm0 to scalar in xmm0
    # Extract upper 128 bits of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add lower and upper 128-bit halves
    vaddpd  %xmm1, %xmm0, %xmm0
    # Now xmm0 has two lanes: [d0+d2, d1+d3]
    # Add the two lanes together
    # Move upper double to a temp, then add
    movhlps %xmm0, %xmm1        # xmm1 = [d1+d3, d1+d3] (broadcast upper to both)
    vaddsd  %xmm1, %xmm0, %xmm0 # xmm0 = d0+d2+d1+d3
    
    # Scalar tail: remaining elements = n % 4
    mov     %rbx, %rcx
    and     $3, %rcx           # rcx = n % 4 = number of remaining elements
    
    # Scalar loop
3:  test    %rcx, %rcx
    jz      4f
    
    vmovsd  %xmm1, (%rsi)
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    addq    $8, %rsi
    decq    %rcx
    jmp     3b
    
4:  # Take square root
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    vzeroupper
    
    pop     %rbx
    ret
    
    .size   nrm2, .-nrm2
