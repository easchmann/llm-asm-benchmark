    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    
    # Save callee-saved registers we use
    pushq %rbx
    pushq %rbp
    
    # Zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    xorpd %xmm3, %xmm3            # scalar accumulator for remainder
    
    # Compute vector iterations and remainder
    movq %rdi, %rax
    movq %rdi, %rbx
    shrq $2, %rax                # rax = n / 4 (full vector iterations)
    andq $3, %rbx                # rbx = n % 4 (remainder elements)
    
    # Set up pointers
    movq %rsi, %rcx              # current x pointer
    movq %rdx, %r8               # current y pointer
    
    # Vector loop: process 4 doubles at a time
    testq %rax, %rax
    jz .Lremainder_setup
    
    .align 16
.Lvector_loop:
    vmovupd (%rcx), %ymm1
    vmovupd (%r8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rcx
    addq $32, %r8
    decq %rax
    jnz .Lvector_loop
    
    # Horizontal sum: ymm0 = [a,b,c,d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c,d]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [a+c, b+d]
    vmovddup %xmm0, %xmm1           # xmm1 = [a+c, a+c]
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0 = [(a+c)+(b+d), b+d]
    # Now xmm0[0] = total sum
    
    # Move to scalar accumulator
    movsd %xmm0, %xmm3
    
.Lremainder_setup:
    # rcx and r8 point to the first unprocessed element
    testq %rbx, %rbx
    jz .Ldone
    
    .align 16
.Lscalar_loop:
    movsd (%rcx), %xmm1
    movsd (%r8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    addq $8, %rcx
    addq $8, %r8
    decq %rbx
    jnz .Lscalar_loop
    
.Ldone:
    movsd %xmm3, %xmm0
    vzeroupper
    popq %rbp
    popq %rbx
    ret

.size dot, .-dot
