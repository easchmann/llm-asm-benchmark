    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a (double)
    #   rsi = x
    #   rdx = y
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Align stack to 16 bytes (pushes above already aligned if entry was aligned)
    # Actually, after 5 pushes, rsp is 40 bytes below original, which is 8 mod 16.
    # We need 16-byte alignment for SSE/AVX operations ideally.
    # Let's just save 'a' to a stack slot.
    
    # Save scalar 'a' to a register and also to stack for broadcast
    # Move a to xmm8 (callee-saved, need to save/restore? No, we just use it, but must preserve for caller)
    # Actually, the plan said use stack for broadcast. Let's stick to that or use a reg.
    # Let's use r12 = n, r13 = x, r14 = y, r15 = scratch/counter
    # Let's store 'a' in [rsp-8] or similar? 
    # Easier: store 'a' in a local stack variable.
    subq    $16, %rsp       # Allocate space, aligns to 16 if we push carefully.
    # Original rsp was 16-byte aligned. 
    # push x5 = 40 bytes. rsp is now (16 - 40) % 16 = 8 mod 16? 
    # If entry rsp is 16-aligned:
    # push rbx -> rsp-8
    # push r12 -> rsp-16
    # push r13 -> rsp-24
    # push r14 -> rsp-32
    # push r15 -> rsp-40
    # sub 16   -> rsp-56
    # 56 % 16 = 8. Not aligned.
    # Let's just adjust to 16.
    # Actually, `subq $16` makes it 56, which is 8 mod 16.
    # We want [rsp+8] or similar to be 16-aligned for potential vector stores? We only use scalar broadcast from memory.
    # `vbroadcastsd ymm, [mem]` requires 16-byte aligned memory operand? Yes, usually.
    # Let's ensure the slot for 'a' is 16-aligned.
    
    # Let's redo the stack setup properly.
    # pop back and redo? No, just adjust.
    # Current state: 5 pushes, sub 16.
    # Let's just use the top of the allocated space.
    # If we just `movsd [rsp], %xmm0`, [rsp] is 8-byte aligned? 
    # 56 % 16 = 8. So [rsp] is at offset 8 from a 16-aligned boundary? 
    # If original rsp was 16k, now rsp is 16k - 56.
    # 16k is 16-aligned. 16k-56 = 16(k-4) + 64 - 56 = 16k-64 + 8.
    # So [rsp] is 8 mod 16. [rsp+8] is 0 mod 16.
    # Let's store 'a' at [rsp+8].
    
    movsd   %xmm0, 8(%rsp)  # Store 'a' at 16-aligned address
    
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x ptr
    movq    %rdx, %r14      # r14 = y ptr
    movq    %r12, %rcx      # rcx = loop counter (elements remaining)
    
    # Main loop: process 4 doubles at a time (32 bytes)
    # While rcx >= 4
.Lmain_loop:
    cmpq    $4, %rcx
    jl      .Lremainder     # If < 4, jump to remainder
    
    # Load 4 doubles from x
    vmovupd %ymm1, 0(%r13)
    
    # Load 4 doubles from y
    vmovupd %ymm2, 0(%r14)
    
    # Broadcast 'a'
    # Load 'a' from 8(%rsp)
    vbroadcastsd %ymm3, 8(%rsp)
    
    # Compute a * x
    vmulpd    %ymm4, %ymm1, %ymm3
    
    # Compute a*x + y
    vaddpd    %ymm5, %ymm4, %ymm2
    
    # Store result to y
    vmovupd 0(%r14), %ymm5
    
    # Update pointers
    addq      $32, %r13
    addq      $32, %r14
    
    # Decrement counter
    subq      $4, %rcx
    
    # Next iteration
    cmpq      $4, %rcx
    jge       .Lmain_loop
    
.Lremainder:
    # Handle remaining 1-3 elements
    # While rcx > 0
    cmpq      $0, %rcx
    je        .Lend_loop    # If 0, done
    
.Lrem_loop:
    # Load x[i]
    movsd   %xmm1, 0(%r13)
    
    # Load y[i]
    movsd   %xmm2, 0(%r14)
    
    # Multiply x[i] by a
    mulsd   %xmm1, 8(%rsp)
    
    # Add to y[i]
    addsd   %xmm2, %xmm1
    
    # Store to y[i]
    movsd   %xmm2, 0(%r14)
    
    # Update pointers
    addq    $8, %r13
    addq    $8, %r14
    
    # Decrement
    subq    $1, %rcx
    
    # Check if more
    cmpq    $0, %rcx
    jg      .Lrem_loop

.Lend_loop:
    # Restore stack and registers
    addq    $16, %rsp       # Undo subq $16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret
    
    .size axpy, .-axpy
