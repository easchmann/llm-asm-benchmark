.globl prefix_sum
.type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

.text
prefix_sum:
    # Check for small n - handle scalar if n < 4
    cmp     $4, %rdi
    jl      .scalar_loop

    # Save callee-saved registers (optional if not used)
    # We'll use vector registers only for the main loop

    # Process vector part (n >= 4)
    xor     %eax, %eax              # scalar running sum
    mov     %rdi, %r8               # copy n
    and     $-4, %r8                # n rounded down to multiple of 4
    xor     %ecx, %ecx              # index

    vpxor   %ymm0, %ymm0, %ymm0     # zero vector (cleanup)
    
    # First element scalar - start the sequence
    mov     (%rsi), %rax
    mov     %rax, (%rdx)
    
    # Vector loop processes 4 elements at a time
    test    %r8, %r8
    jz      .handle_remainder

    # Load first 4 elements and create prefix sums
    # We'll use the classic "shift and add" approach
    vmovdqu (%rsi), %ymm1           # a[0..3]
    
    # Compute prefix sum of vector with horizontal accumulation
    vpslldq $8, %ymm1, %ymm2        # shift right by 8 bytes
    vpaddq  %ymm2, %ymm1, %ymm3     # partial sums: [a0+a1, a1+a2, a2+a3, a3+0]
    
    vpslldq $16, %ymm3, %ymm2       # shift by 16 bytes
    vpaddq  %ymm2, %ymm3, %ymm4     # [a0+a1+a2+a3, a1+a2+a3+0, ...]
    
    # Now add the running sum from previous iterations
    # First, broadcast scalar running sum to vector
    vmovq   %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5
    
    vpaddq  %ymm5, %ymm4, %ymm6     # add running sum to all 4 results
    vmovdqu %ymm6, (%rdx)           # store to output
    
    # Update running sum: rsi += sum of all 4
    mov     24(%rdx), %rax          # last element we just stored

    # Process remaining vector chunks
    mov     $4, %rcx
    cmp     %r8, %rcx
    jge     .handle_remainder

.align 16
.vector_loop:
    vmovdqu (%rsi,%rcx,8), %ymm1    # a[rcx..rcx+3]
    
    # Compute prefix sum within vector
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm3
    
    vpslldq $16, %ymm3, %ymm2
    vpaddq  %ymm2, %ymm3, %ymm4
    
    # Add running sum
    vmovq   %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm6
    
    vmovdqu %ymm6, (%rdx,%rcx,8)    # store to out[i..i+3]
    
    # Update running sum
    mov     24(%rdx,%rcx,8), %rax
    
    add     $4, %rcx
    cmp     %r8, %rcx
    jl      .vector_loop

.handle_remainder:
    # Handle trailing elements (n % 4)
    cmp     %r8, %rdi
    jle     .done
    
    # Process remaining elements scalar
    mov     %r8, %rcx
.align 16
.remainder_loop:
    mov     (%rsi,%rcx,8), %rax
    add     %rax, %rax              # placeholder, will fix below
    # Actually, simpler: just do scalar add
    mov     (%rsi,%rcx,8), %r9
    add     %r9, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .remainder_loop
    jmp     .done

.scalar_loop:
    # Scalar implementation for small n (1..3)
    xor     %eax, %eax
    xor     %ecx, %ecx
.align 16
.scalar_loop_inner:
    mov     (%rsi,%rcx,8), %r9
    add     %r9, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .scalar_loop_inner

.done:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum
