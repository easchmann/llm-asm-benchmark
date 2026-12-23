    .text
    .globl dot
    .type dot, @function
dot:
    # Arguments:
    # rdi: n
    # rsi: x
    # rdx: y

    # Align stack to 32 bytes for vmovapd (optional safety, though vmovupd is used)
    push %rbp
    mov %rsp, %rbp

    # Zero accumulator
    vpxor %ymm0, %ymm0, %ymm0

    # Check if enough elements for ymm processing (at least 4)
    cmp $4, %rdi
    jl .L_scalar_init

    # Move rdi to counter
    mov %rdi, %rcx

    # Mask for loop count (keep rcx for total count later)
    mov %rdi, %rax
    
    # Calculate count / 4
    shr $2, %rax
    
    # Align used later? No, assume unaligned.

.L_loop_ymm:
    vmovupd (%rsi), %ymm1        # Load 4 doubles from x
    vmovupd (%rdx), %ymm2        # Load 4 doubles from y
    vmulpd %ymm1, %ymm2, %ymm1   # Multiply
    vaddpd %ymm1, %ymm0, %ymm0   # Add to accumulator
    
    add $32, %rsi                # Advance x pointer (4 * 8 bytes)
    add $32, %rdx                # Advance y pointer (4 * 8 bytes)

    dec %rax
    jnz .L_loop_ymm

    # Horizontal sum of ymm0 to get scalar result in xmm0
    # vextractf128 $1, %ymm0, %xmm1
    # vaddpd %xmm0, %xmm1, %xmm0
    # vhaddpd %xmm0, %xmm0, %xmm0
    
    # Manual horizontal sum (often faster than vhaddpd):
    vmovhlps %xmm0, %xmm0, %xmm1   # Move high 2 dwords to low
    vaddsd %xmm0, %xmm1, %xmm0     # Add low dwords (partial)

    # Note: We need to keep the full 128-bit sum, not just 64-bit yet
    # Let's restart the horizontal reduction carefully.
    
    # vextractf128 puts high 128 of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add upper 128 to lower 128
    vaddpd %xmm0, %xmm1, %xmm0
    # Now xmm0 contains 2 doubles. We need to sum them.
    vpermilpd $1, %xmm0, %xmm1     # Swap doubles in xmm1
    vaddsd %xmm1, %xmm0, %xmm0     # Result scalar is in low 64 bits of xmm0

    # Handle remainder
    # Remaining count: total (rcx) & 3
    and $3, %rcx
    jz .L_done

.L_scalar_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .L_scalar_loop
    jmp .L_done

.L_scalar_init:
    # Handle case where n < 4 (or if logic jumped here initially)
    # rcx already holds n if we didn't overwrite it yet? 
    # Actually, rdi holds n. Let's move it to rcx.
    mov %rdi, %rcx
    # We jumped here if n < 4. So process all n in scalar.
    jmp .L_scalar_loop

.L_done:
    # Restore stack and return
    pop %rbp
    ret

    .size dot, .-dot
