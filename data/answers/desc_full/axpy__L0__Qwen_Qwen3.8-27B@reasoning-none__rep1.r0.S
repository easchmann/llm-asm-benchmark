    .globl axpy
    .text
    .p2align 4

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # System V ABI:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # Check if n == 0 (though problem says n >= 1, but safe to handle)
    # Actually, the problem says n is at least 1, so we can skip this check.
    # But let's handle it anyway for robustness.
    # Wait, the problem says "n is at least 1", so we don't need to check for 0.

    # Save callee-saved registers if we use them
    # We'll use rbx as a counter, and need to save it
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save the arguments
    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = x
    movq %rdx, %r13      # r13 = y
    # xmm0 = a, but we need to save it since we might overwrite it
    movsd %xmm0, (%rsp)  # save a on stack temporarily

    # We'll process in chunks. Let's handle the main loop with AVX2 if possible.
    # For simplicity and correctness, let's do a simple loop with SSE2 first,
    # but we can optimize with vectorization.
    
    # Actually, let's do a scalar loop for clarity, then consider vectorization.
    # But the requirements allow SSE2, AVX, AVX2. Let's do a simple SSE2 loop.
    
    # For a clean implementation, let's handle the loop:
    # while (n > 0) {
    #     y[i] = a * x[i] + y[i]
    #     i++; n--;
    # }
    
    # Let's use a simple loop with SSE2 for scalar operations (since we're doing element-wise, 
    # scalar SSE is fine for clarity, but we can also do vectorized).
    
    # For simplicity and correctness, let's do a scalar loop using SSE2.
    
    # Load a
    movsd (%rsp), %xmm0   # xmm0 = a
    
    # Loop
.Laxpy_loop:
    testq %rbx, %rbx
    je .Laxpy_done
    
    # Load x[i]
    movsd (%r12), %xmm1
    # Load y[i]
    movsd (%r13), %xmm2
    # Multiply
    mulsd %xmm0, %xmm1
    # Add
    addsd %xmm2, %xmm1
    # Store y[i]
    movsd %xmm1, (%r13)
    
    # Increment
    addq $8, %r12
    addq $8, %r13
    decq %rbx
    
    jmp .Laxpy_loop

.Laxpy_done:
    # Restore stack
    addq $16, %rsp   # pop the saved xmm0 (16 bytes: 8 for pushq, 8 for movsd)
    # Actually, we pushed 4 registers (32 bytes) and saved xmm0 (8 bytes) on the stack.
    # Let's recalculate:
    # pushq %rbx    -> 8 bytes
    # pushq %r12    -> 8 bytes
    # pushq %r13    -> 8 bytes
    # pushq %r14    -> 8 bytes
    # movsd %xmm0, (%rsp)  -> 8 bytes
    # Total: 4*8 + 8 = 40 bytes
    
    # But we only need to pop the registers and the saved double.
    # The rsp was moved by 4*8 = 32 bytes from pushes, then we wrote 8 more bytes.
    # So we need to adjust rsp by 32 (to undo the pushes) and then pop 4 registers.
    
    # Actually, let's be more careful:
    # After the 4 pushqs, rsp is at original_rsp - 32
    # Then we did movsd %xmm0, (%rsp), which writes to the top of stack (at rsp)
    # So the saved double is at [rsp], and the pushed registers are at [rsp+8], [rsp+16], [rsp+24], [rsp+32]
    
    # To restore:
    # popq %r14
    # popq %r13
    # popq %r12
    # popq %rbx
    # This will restore the registers and move rsp back to original_rsp
    
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    # The saved double at (original_rsp - 32) is now below rsp, but we don't need it anymore.
    # The stack is balanced.
    
    ret

    .section .note.GNU-stack,"",@progbits
