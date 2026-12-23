.text
.globl dot

dot:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = pointer to x array (doubles)
    # rdx = pointer to y array (doubles)
    # Return value: xmm0 (double precision float)
    
    xorpd %xmm0, %xmm0  # Accumulator 1
    xorpd %xmm1, %xmm1  # Accumulator 2
    
    mov %rdi, %rax      # rax = n
    shr $2, %rax        # rax = n / 4 (process 4 elements per iteration)
    
    cmp $0, %rax
    je .remainder
    
.loop:
    # Process first pair of doubles (elements i and i+1)
    movapd (%rsi), %xmm2        # Load x[i], x[i+1]
    movapd (%rdx), %xmm3        # Load y[i], y[i+1]
    mulpd %xmm3, %xmm2          # Multiply element-wise
    addpd %xmm2, %xmm0          # Accumulate
    
    # Process second pair of doubles (elements i+2 and i+3)
    movapd 16(%rsi), %xmm2      # Load x[i+2], x[i+3]
    movapd 16(%rdx), %xmm3      # Load y[i+2], y[i+3]
    mulpd %xmm3, %xmm2          # Multiply element-wise
    addpd %xmm2, %xmm1          # Accumulate in separate register
    
    add $32, %rsi               # Advance x by 4 doubles (32 bytes)
    add $32, %rdx               # Advance y by 4 doubles (32 bytes)
    
    dec %rax
    jnz .loop
    
    # Merge the two accumulators
    addpd %xmm1, %xmm0
    
.remainder:
    # Handle remaining elements (0-3)
    mov %rdi, %rax
    and $3, %rax                # rax = n % 4
    
    cmp $0, %rax
    je .done
    
.remainder_loop:
    movsd (%rsi), %xmm2         # Load single double from x
    movsd (%rdx), %xmm3         # Load single double from y
    mulsd %xmm3, %xmm2          # Multiply
    addsd %xmm2, %xmm0          # Accumulate (adds to low 64-bit only)
    
    add $8, %rsi                # Advance x by one double
    add $8, %rdx                # Advance y by one double
    
    dec %rax
    jnz .remainder_loop
    
.done:
    ret
