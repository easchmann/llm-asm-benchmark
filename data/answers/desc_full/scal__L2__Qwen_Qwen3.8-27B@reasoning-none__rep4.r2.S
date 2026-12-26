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
    pushq %r14
    
    movq %rdi, %r12      # r12 = n
    movq %rsi, %rbx      # rbx = x pointer
    
    # Broadcast scalar a to YMM register using vpbroadcastq
    # a is in %xmm0 (low 64 bits)
    vpbroadcastq %xmm0, %ymm0   # Now %ymm0 has a in all 4 lanes
    
    # Main loop: process 4 doubles at a time
    movq %rbx, %r13          # r13 = current pointer
    movq %r12, %r14          # r14 = remaining count
    
    # Align to 4
    andq $-4, %r14           # r14 = n & ~3
    
1:
    cmpq $0, %r14
    je 2f
    
    vmovupd (%r13), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13)
    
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
    
    vmovsd (%r13), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1   # %xmm0 has a in low 64 bits
    vmovsd %xmm1, (%r13)
    
    addq $8, %r13
    subq $1, %r14
    jmp 3b
    
4:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    
    .size scal, .-scal
