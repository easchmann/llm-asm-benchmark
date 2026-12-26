# axpy: y[i] = y[i] + a * x[i] for i in [0, n)
# System V x86-64: rdi=n, rsi=x, rdx=y, xmm0=a
# Uses AVX (YMM) for the vectorized part, scalar for the remainder.

.text
.globl axpy
.type axpy, @function

axpy:
    # Arguments:
    #   rdi = n
    #   rsi = x
    #   rdx = y
    #   xmm0 = a

    # Compute n rounded down to a multiple of 4
    # rax = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax          # rax = largest multiple of 4 <= n

    # Broadcast a into all four lanes of ymm0
    # We need to create [a, a, a, a] from the scalar in xmm0 (lower 64 bits)
    
    # First, let's get 'a' into a clean state in xmm1
    vmovsd  %xmm0, %xmm1       # xmm1 lower 64 = a, upper 64 = undefined
    
    # We need to broadcast the lower 64 bits of xmm1 to all 256 bits of ymm0.
    # The instruction vbroadcastsd requires a memory source.
    # Since we want to avoid stack usage if possible, let's see if there's a register-only way.
    
    # One way: 
    # 1. Ensure the lower 128 bits of a YMM register contain [a, a]
    # 2. Use vinsertf128 to copy that to the upper 128 bits.
    
    # To get [a, a] in an XMM register from [a, ?]:
    # We can use vinsertf128? No, that's for YMM.
    # We can use vpermilps? No, that's for single precision.
    # We can use vpermpd? It permutes 64-bit lanes.
    # If we have [a, x] in xmm1, can we get [a, a]?
    # vpermpd with mask 0x55 would swap them? No, 0b01010101.
    # Lanes: 0,1,2,3.
    # If we have a in lane 0, and garbage in lane 1.
    # We need to duplicate lane 0 to lane 1.
    # vpermpd cannot duplicate a lane to another position. It only permutes existing lanes.
    
    # Alternative:
    # Store 'a' to stack, broadcast from stack.
    # This is the most reliable way without complex permutations or multiple instructions that might not be optimal.
    # Given the constraints and the previous failure, using a small stack frame is the safest bet.
    
    pushq   %rax
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi
    
    # Allocate space for 'a' and align it (8-byte alignment is sufficient for vbroadcastsd)
    # rsp is 16-byte aligned at function entry. After 5 pushes (40 bytes), rsp is 16-aligned + 40?
    # Actually, let's just allocate a local variable.
    subq    $16, %rsp          # Allocate 16 bytes, keeping 16-byte alignment
    
    movsd   %xmm0, 0(%rsp)     # Store 'a' at rsp+0
    vbroadcastsd 0(%rsp), %ymm0 # ymm0 = [a, a, a, a]
    
    # rax has n & -4
    # rdi has n
    # rsi has x
    # rdx has y
    
    # Set up loop counter
    xorl    %ecx, %ecx              # i = 0
    
    # Vector loop: process 4 doubles at a time
    .Lvec_loop:
        cmpq    %rcx, %rax
        jge     .Lvec_done
        
        # Load x[4*i ... 4*i+3]
        vmovupd (%rsi, %rcx, 8), %ymm1
        # Multiply by a
        vmulpd  %ymm0, %ymm1, %ymm1
        # Load y[4*i ... 4*i+3]
        vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1
        # Store back to y
        vmovupd %ymm1, (%rdx, %rcx, 8)
        
        addq    $4, %rcx
        jmp     .Lvec_loop
    
    .Lvec_done:
        # Scalar loop for remaining elements
        # rcx is now at 4 * (n/4), which is the start of the remainder
        # We need to process from rcx to n
        
    .Lscalar_loop:
        cmpq    %rcx, %rdi
        jge     .Lscalar_done
        
        vmulsd  (%rsi, %rcx, 8), %xmm0, %xmm1
        vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx, %rcx, 8)
        
        addq    $1, %rcx
        jmp     .Lscalar_loop
    
    .Lscalar_done:
        vzeroupper
        
        addq    $16, %rsp          # Restore stack allocation
        popq    %rdi
        popq    %rsi
        popq    %rdx
        popq    %rcx
        popq    %rax
        ret

.size axpy, .-axpy
