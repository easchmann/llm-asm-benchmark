    .text
    .globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Prologue
    push %rbp
    mov %rsp, %rbp

    xor %rax, %rax          # scalar running sum = 0
    mov $0, %rcx            # loop index i = 0

    # Check if n >= 4 for vectorized loop
    cmp $4, %rdi
    jl .L_scalar_loop

    # Vectorized loop processing 4 longs per iteration using ymm
    vpxor %ymm0, %ymm0, %ymm0  # running sum vector (4 lanes), initially zero
    xor %r8, %r8            # element index for vector loop

.L_vector_loop:
    # Load 4 longs from a[r8]
    vmovdqu (%rsi, %r8, 8), %ymm1
    # Add to running sum (element-wise)
    vpaddq %ymm1, %ymm0, %ymm0
    # Store to out[r8]
    vmovdqu %ymm0, (%rdx, %r8, 8)
    # Advance index by 4
    add $4, %r8
    # Continue while r8 + 4 <= n (i.e., r8 <= n - 4)
    lea -4(%rdi), %rax
    cmp %rax, %r8
    jle .L_vector_loop

    # After vector loop, extract the total from lane 3 into rax
    # Use vpermq to extract element 3 (high lane) to a regular register
    vpermq $0b00001111, %ymm0, %ymm0  # duplicate element 3 to all lanes
    vmovq %xmm0, %rax                  # low 64 bits = element 3 value

    # Set scalar index to number of elements processed
    mov %r8, %rcx

    # Tail scalar loop for remaining 0-3 elements
.L_scalar_loop:
    cmp %rdi, %rcx
    jge .L_done
    mov (%rsi, %rcx, 8), %r9
    add %r9, %rax
    mov %rax, (%rdx, %rcx, 8)
    inc %rcx
    jmp .L_scalar_loop

.L_done:
    # Epilogue
    leave
    ret

    .size prefix_sum, .-prefix_sum
