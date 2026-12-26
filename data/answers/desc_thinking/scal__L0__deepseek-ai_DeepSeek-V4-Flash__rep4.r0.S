.globl scal
.text

scal:
    # Arguments: 
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)
    
    # Save callee-saved registers we use
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r14
    
    # We'll use rcx as index, and vectorize with AVX2 ymm registers
    # Process 4 doubles at a time with ymm (256-bit)
    
    movq %rdi, %rcx                    # rcx = n (loop counter)
    testq %rcx, %rcx                   # if n == 0, nothing to do
    jz .Lreturn
    
    # Broadcast scalar 'a' to all 4 lanes in ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Compute how many elements we can process in chunks of 4
    movq %rcx, %r14                    # r14 = n
    sarq $2, %r14                      # r14 = n / 4 (number of 4-element chunks)
    shlq $2, %r14                      # r14 = (n/4) * 4 (elements processed in vector loop)
    
    xorq %rax, %rax                    # rax = 0 (index for vector loop)
    
.Lvector_loop:
    cmpq %r14, %rax                    # if index >= vector_end, exit
    jge .Lscalar_loop_start
    
    vmulpd (%rsi,%rax,8), %ymm0, %ymm1 # ymm1 = a * x[i..i+3]
    vmovupd %ymm1, (%rsi,%rax,8)       # store result back
    
    addq $4, %rax                      # advance index by 4
    jmp .Lvector_loop
    
.Lscalar_loop_start:
    # Handle remaining elements (n % 4)
.Lscalar_loop:
    cmpq %rcx, %rax                    # if index >= n, done
    jge .Ldone
    
    movsd (%rsi,%rax,8), %xmm1         # load x[i]
    mulsd %xmm0, %xmm1                 # xmm1 = a * x[i]
    movsd %xmm1, (%rsi,%rax,8)         # store result
    
    incq %rax                          # advance index
    jmp .Lscalar_loop
    
.Ldone:
    vzeroupper                         # clear upper AVX state
    
.Lreturn:
    popq %r14
    popq %rbx
    popq %rbp
    ret
    
.section .note.GNU-stack,"",@progbits
