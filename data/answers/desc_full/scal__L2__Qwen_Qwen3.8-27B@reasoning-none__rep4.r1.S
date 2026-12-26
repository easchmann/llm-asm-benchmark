    .text
    .globl scal
    .type scal, @function

scal:
    # System V calling convention:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (double *)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq %rdi, %r12      # r12 = n
    movq %rsi, %rbx      # rbx = x pointer
    
    # Broadcast scalar a to YMM register
    # a is in %xmm0 (low 64 bits)
    # Move to %xmm1, then use vinsertf128 to replicate
    vmovd %xmm0, %xmm1
    # Zero the high 64 bits of %xmm1 by moving a 64-bit zero? 
    # Actually, we can just use vmovapd with a known pattern.
    # Simpler: use vinsertf128 which copies 128-bit chunks.
    # First, ensure %xmm1 has a in low 64 bits and 0 in high 64 bits.
    # vmovd only moves 64 bits, so high 64 bits are undefined.
    # Let's use: vmovd $0, ... no.
    # Alternative: just use scalar multiplies.
    
    # Let's do 4 elements at a time using YMM, but broadcast correctly.
    # Proper broadcast: 
    #   vmovd %xmm0, %xmm1       # low 64 bits = a, high 64 bits = ???
    #   # To zero high 64 bits: we can do vmovd $0, %xmm1 high? No such instruction.
    #   
    # Let me just use a different approach: store a to stack, then load with vmovapd to broadcast.
    
    # Store a to stack
    movsd %xmm0, 24(%rsp)   # Save a to stack (after 3 pushes = 24 bytes)
    
    # Now load it as a 256-bit value: this will give us a, a, 0, 0 or a, a, a, a?
    # vmovapd loads 256 bits from memory. If we stored only 8 bytes, the rest is stack garbage.
    # So that won't work for broadcasting.
    
    # Cleanest: use vpbroadcastq from a memory location with a.
    # Store a, then pblend or vpbroadcastq.
    
    movsd %xmm0, 8(%rsp)    # Store a to stack
    
    # vpbroadcastq %xmm1, %ymm1 takes the low 64 bits of %xmm1 and broadcasts to all 4 lanes
    vmovd %xmm0, %xmm1
    vpbroadcastq %xmm1, %ymm1   # Now %ymm1 has a in all 4 lanes
    
    # Main loop: process 4 doubles at a time
    movq %rbx, %r13          # r13 = current pointer
    movq %r12, %r14          # r14 = remaining count
    
    # Align to 4
    andq $-4, %r14           # r14 = n & ~3
    
1:
    cmpq $0, %r14
    je 2f
    
    vmovupd (%r13), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    
    addq $32, %r13
    subq $4, %r14
    jmp 1b
    
2:
    # Tail: process remaining elements (n % 4)
    # r13 currently points to rbx + (n&~3)*8
    # We need to process n - (n&~3) more elements
    movq %r12, %r14
    andq $3, %r14            # r14 = tail count (0-3)
    
3:
    cmpq $0, %r14
    je 4f
    
    vmovsd (%r13), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0   # %xmm1 has a in low 64 bits
    vmovsd %xmm0, (%r13)
    
    addq $8, %r13
    subq $1, %r14
    jmp 3b
    
4:
    popq %r13
    popq %r12
    popq %rbx
    ret
    
    .size scal, .-scal
