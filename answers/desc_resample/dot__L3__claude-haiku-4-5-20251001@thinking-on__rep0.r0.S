.globl dot
.text
dot:
    # rdi = n (long), rsi = x (const double*), rdx = y (const double*)
    # Return value in xmm0
    
    vxorpd %ymm0, %ymm0, %ymm0    # Initialize accumulator to 0
    
    mov %rsi, %r8                 # r8 = pointer to x
    mov %rdx, %r9                 # r9 = pointer to y
    
    mov %rdi, %rax
    shr $2, %rax                  # rax = n / 4 (number of 4-element chunks)
    
    test %rax, %rax
    jz .remainder
    
.loop:
    vmovupd 0(%r8), %ymm1         # Load 4 doubles from x
    vmovupd 0(%r9), %ymm2         # Load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1    # Multiply element-wise
    vaddpd %ymm1, %ymm0, %ymm0    # Accumulate
    
    add $32, %r8                  # Next 4 doubles in x (4 * 8 bytes)
    add $32, %r9                  # Next 4 doubles in y
    
    dec %rax
    jnz .loop
    
.remainder:
    mov %rdi, %rax
    and $3, %rax                  # rax = n % 4
    
    test %rax, %rax
    jz .sum
    
    xor %rcx, %rcx                # Counter for remainder elements
    
.rem_loop:
    cmp %rcx, %rax
    je .sum
    
    movsd 0(%r8), %xmm1           # Load single double from x
    movsd 0(%r9), %xmm2           # Load single double from y
    mulsd %xmm2, %xmm1            # Multiply
    addsd %xmm1, %xmm0            # Add to accumulator
    
    add $8, %r8
    add $8, %r9
    inc %rcx
    jmp .rem_loop
    
.sum:
    # Horizontal sum of 4 elements in ymm0
    vextractf128 $1, %ymm0, %xmm1  # Extract upper 128 bits [ymm0[3], ymm0[2]]
    addpd %xmm1, %xmm0             # Add to lower 128 bits [ymm0[1], ymm0[0]]
    haddpd %xmm0, %xmm0            # Horizontal add: sum all 4 elements
    
    ret
