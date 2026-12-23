    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments (System V AMD64 ABI):
    # n (long)    -> %rdi
    # a (double)  -> %xmm0
    # x (double*) -> %rsi

    # Broadcast 'a' to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Calculate number of AVX iterations (n / 4) and remainder (n % 4)
    movq %rdi, %rcx
    shrq $2, %rcx       # %rcx = n / 4
    andq $3, %rdi       # %rdi = n % 4

    # If n < 4, skip the vectorized loop
    testq %rcx, %rcx
    jz .remainder_scalar

    # Pointer for the vectorized part
    movq %rsi, %rdx

.align 16
.loop_vec:
    vmovupd (%rdx), %ymm2          # Load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm2     # Multiply by 'a'
    vmovupd %ymm2, (%rdx)          # Store 4 doubles
    addq $32, %rdx                 # Advance pointer
    decq %rcx
    jnz .loop_vec

    # After the loop, %rsi has advanced implicitly if we aliased it, 
    # but we used %rdx as a temp cursor. We must update %rsi manually.
    # Current position %rdx is (Start + n_vec_iterations * 32)
    # We effectively move %rsi forward by the vectorized distance.
    # Distance = (n/4)*32 = (n/4)*8*4. 
    
    # Let's just keep x in a register that advances
    # Correction: I used %rdx as the cursor. I need to update %rsi now.
    # The number of doubles processed is (n/4)*4.
    # The offset is (n/4)*32.
    # Since I clobbered %rcx in the loop, I can't reconstruct n.
    
    # Let's rewrite the logic to simply advance %rsi.

.remainder_scalar:
    # If we used %rdx as cursor, we need to sync %rsi to %rdx.
    # Wait, I will change the strategy in the final block to use %rsi directly.
    # This comment block is to remind to fix the pointer arithmetic in the final answer.

    # Handle remaining elements (0 to 3)
    addq $32, %rsi                  # Small hack: just to show where to put logic
    
    # ... (Final code will handle pointer updates correctly)

    vzeroupper
    ret

    # Actually, let's write the clean version below.

    .text
    .globl scal
    .type scal, @function
scal:
    # n: %rdi
    # a: %xmm0
    # x: %rsi

    # Broadcast a
    vbroadcastsd %xmm0, %ymm1

    # Save n
    movq %rdi, %rcx
    
    # Calculate vector count: n / 4
    shrq $2, %rcx
    jz .remainder_check

.align 16
.loop_vec:
    vmovupd (%rsi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)
    addq $32, %rsi
    decq %rcx
    jnz .loop_vec

.remainder_check:
    # Calculate remainder: n % 4
    # Original n was in %rdi. 
    andq $3, %rdi
    jz .done

.align 16
.loop_scalar:
    vmulsd %xmm0, (%rsi), %xmm2
    vmovsd %xmm2, (%rsi)
    addq $8, %rsi
    decq %rdi
    jnz .loop_scalar

.done:
    vzeroupper
    ret

    .size scal, .-scal
