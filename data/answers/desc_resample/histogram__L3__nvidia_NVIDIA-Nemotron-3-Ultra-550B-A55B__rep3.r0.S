.globl histogram
.type histogram, @function
histogram:
    # Save hist pointer in r8 (caller-saved)
    mov %rcx, %r8

    # Save n and data on stack (we need them after zeroing)
    push %rdi
    push %rsi

    # Zero hist array using AVX2 (32 bytes per iteration)
    vxorps %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov %r8, %rdi                       # hist pointer
    mov %rdx, %rcx                      # nbins
    mov %rcx, %rax                      # copy nbins
    and $3, %rax                        # remainder (0-3)
    shr $2, %rcx                        # number of 4-element chunks
    test %rcx, %rcx
    jz .zero_remainder
.zero_loop:
    vmovdqu %ymm0, (%rdi)               # store 4 zeros
    add $32, %rdi
    dec %rcx
    jnz .zero_loop
.zero_remainder:
    test %rax, %rax
    jz .zero_done
    # Use xmm0 (lower 64 bits zero) for remaining elements
.zero_rem_loop:
    movq %xmm0, (%rdi)
    add $8, %rdi
    dec %rax
    jnz .zero_rem_loop
.zero_done:

    # Restore n and data
    pop %rsi            # data
    pop %rdi            # n

    # Main histogram loop
    mov %rdi, %rcx      # n
    cmp $4, %rcx
    jl .scalar_main

    # Process 4 elements per iteration
    shr $2, %rcx        # number of 4-element groups
.main_loop:
    mov (%rsi), %rax            # data[i]
    mov 8(%rsi), %rdx           # data[i+1]
    mov 16(%rsi), %r9           # data[i+2]
    mov 24(%rsi), %r10          # data[i+3]

    incq (%r8, %rax, 8)         # hist[data[i]]++
    incq (%r8, %rdx, 8)         # hist[data[i+1]]++
    incq (%r8, %r9, 8)          # hist[data[i+2]]++
    incq (%r8, %r10, 8)         # hist[data[i+3]]++

    add $32, %rsi
    dec %rcx
    jnz .main_loop

    # Handle remainder (0-3 elements)
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .done
    mov %rax, %rcx
.scalar_main:
    mov (%rsi), %rax
    incq (%r8, %rax, 8)
    add $8, %rsi
    dec %rcx
    jnz .scalar_main

.done:
    ret
