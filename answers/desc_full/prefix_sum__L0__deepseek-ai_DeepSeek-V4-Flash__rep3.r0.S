    .text
    .globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Prologue
    push %rbp
    mov %rsp, %rbp

    xor %rax, %rax          # s = 0
    mov %rdi, %rcx          # i (loop index) = 0

    # Check for AVX2 support (not really, just use it; OS requirement satisfied)
    # Since n >= 1, start scalar until we have 4 elements possible.
    
    # First handle scalar prefix sum for the first block until we have 4 elements
    cmp $4, %rdi
    jl .L_scalar_loop

    # Vectorized loop with 4 longs per iteration using ymm (4x 64-bit)
    xor %rax, %rax
    xor %r8, %r8            # lane offset (index for vectorized)
    vpxor %ymm0, %ymm0, %ymm0  # running sum vector (4 lanes), initially zero

.L_vector_loop:
    # Load 4 longs from a[r8]
    vmovdqu (%rsi, %r8, 8), %ymm1
    # Add to running sum
    vpaddq %ymm1, %ymm0, %ymm0
    # Store to out[r8]
    vmovdqu %ymm0, (%rdx, %r8, 8)
    # Advance loop: r8 += 4, i += 4
    add $4, %r8
    # Update scalar s? No, we keep vector lanes.
    cmp %rdi, %r8
    jle .L_vector_loop   # while r8 < n (but since r8 is in element index)

    # After vector loop, we may have leftover elements; scalar prefix needs the last
    # vector's last lane equals total accumulated up to that point.
    vpextrq $3, %ymm0, %rax    # take lane 3 as current total

    # Adjust r8 back to the number of elements processed (r8 == n, or n-remainder)
    # r8 currently = number elements processed (multiple of 4)
    mov %r8, %rcx   # i = processed_count

    # Remaining scalar loop for tail (<4 elements)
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
