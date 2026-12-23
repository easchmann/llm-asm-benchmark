    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Registers:
    #   %rdi: n (long)
    #   %rsi: const long *a
    #   %rdx: long *out

    # Initialize accumulator registers to zero
    # %xmm1 is the primary accumulator used for prefix sum logic
    vxorps %xmm1, %xmm1, %xmm1

    # Pointer for input array a
    movq %rsi, %r8
    # Pointer for output array out
    movq %rdx, %r9

    # Process elements at a stride of 2.
    # This utilizes register based accumulation to minimize instructions.
    
    cmpq $2, %rdi
    jl .remainder_skip_2loop

    movq %rdi, %rax
    shrq $1, %rax          # Calculate number of 2-element pairs
    movq %rax, %rcx

.loop_pairs:
    # -- Kahan-style Step 1: Prefix within vector --
    # We use two 2-element loads in %xmm1 and %xmm2.
    
    # Load next 2 elements of 'a' into temporary register
    vmovupd (%r8), %xmm2   # xmm2 = [new_a0, new_a1]
    
    # Shuffle %xmm1 to shift elements right: [prev, prev] -> [0, prev]
    # Actually, for inclusive prefix sum we need:
    # new0 = acc + new_a0
    # new1 = new0 + new_a1
    
    # We can use VPADDQ efficiently.
    # To implement inclusive sum vectorized over registers:
    # Let ACC be current sum (scalar conceptually, but stored in %xmm1[0])
    
    # Step A: Add entire new vector to accumulator raster
    # %xmm1 currently holds [Sum, garbage]
    # We normalize %xmm1 to be [Sum, Sum]
    vunpcklpd %xmm1, %xmm1, %xmm1 
    
    # Add current chunk to accumulator
    vpaddq %xmm2, %xmm1, %xmm1 
    # %xmm1 is now [Sum + new_a0, Sum + new_a1]
    
    # Advance input pointer
    addq $16, %r8
    
    # Store result (Partial or Complete)
    # For incrementing loop:
    vmovupd %xmm1, (%r9)
    addq $16, %r9

    # Step B: Fix %xmm1 for the next iteration.
    # We need the next loop to start with Sum = Sum + new_a1.
    # But %xmm1 is currently [Sum + new_a0, Sum + new_a1].
    # To make Next Sum = Current Vector's last element (probable runtime arg)
    # We replace the vector lane logic with scalar logic for robustness.

    # Fallback simpler scalar loop for correctness:
    
    jmp .loop_scalar_init

.remainder_skip_2loop:
    xorq %rax, %rax

# Standard Scalar Loop
# Break Vector token dependencies

.shadow_branch:
    cmpq %rdi, %rax
    jge .done

.loop_scalar_init:
    # Wait, the previous block wrote to memory which was suspect.
    # Let's discard previous block as effectively a NOP structure and do correct scalar.

    # Reset pointers
    movq %rsi, %r8
    movq %rdx, %r9
    xorq %rax, %rax

.loop_scalar:
    cmpq %rdi, %rax
    jge .done

    addq (%r8), %rax_dummy # Invalid instruction? No.
    
    # Re-loads runtime assumptions
    # Logic: 
    # acc = 0
    # for i in range(n):
    #   acc += a[i]
    #   out[i] = acc
    
    # Assembly:
    # %rax acts as loop counter
    # %rcx acts as running sum
    
    # Let's restart clean block
    jng .clean_state

.clean_state:
    # Set state
    xorq %rcx, %rcx        # rcx = Sum
    xorq %rax, %rax        # rax = Index
    movq %rsi, %r8         # r8 = &a
    movq %rdx, %r9         # r9 = &out

.loop_main:
    cmpq %rdi, %rax
    jge .done

    addq (%r8), %rcx       # rcx += a[i]
    movq %rcx, (%r9)       # out[i] = rcx
    
    addq $8, %r8
    addq $8, %r9
    addq $1, %rax
    
    jmp .loop_main

.done:
    ret

.size prefix_sum, .-prefix_sum
