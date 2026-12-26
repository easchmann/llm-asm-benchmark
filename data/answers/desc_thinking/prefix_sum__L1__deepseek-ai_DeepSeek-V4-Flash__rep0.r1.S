.globl prefix_sum
.type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

.text
prefix_sum:
    # Small n: handle scalar
    cmp     $4, %rdi
    jl      .scalar_loop

    # Initialize
    xor     %eax, %eax              # running sum = 0
    mov     %rdi, %r8               # n
    and     $-4, %r8                # n rounded down to multiple of 4
    xor     %ecx, %ecx              # index

    # Process first 4 elements
    vpxor   %ymm0, %ymm0, %ymm0     # zero vector

    # Load a[0..3]
    vmovdqu (%rsi), %ymm1

    # Prefix sum within vector
    vpslldq $8, %ymm1, %ymm2        # shift right by 8 bytes
    vpaddq  %ymm2, %ymm1, %ymm3     # partial: [a0+a1, a1+a2, a2+a3, a3]

    vpslldq $16, %ymm3, %ymm2       # shift by 16 bytes
    vpaddq  %ymm2, %ymm3, %ymm4     # [a0+a1+a2, a1+a2+a3, a2+a3, a3]

    # Now add running sum (0 for first chunk)
    vpaddq  %ymm0, %ymm4, %ymm5
    vmovdqu %ymm5, (%rdx)

    # Update running sum: last element of this chunk
    mov     24(%rdx), %rax

    # Loop for remaining chunks (if any)
    mov     $4, %rcx
    cmp     %r8, %rcx
    jge     .handle_remainder

.align 16
.vector_loop:
    # Load a[rcx..rcx+3]
    vmovdqu (%rsi,%rcx,8), %ymm1

    # Prefix sum within vector
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm3

    vpslldq $16, %ymm3, %ymm2
    vpaddq  %ymm2, %ymm3, %ymm4

    # Add running sum
    vmovq   %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm6

    vmovdqu %ymm6, (%rdx,%rcx,8)

    # Update running sum: last element of this chunk
    mov     24(%rdx,%rcx,8), %rax

    add     $4, %rcx
    cmp     %r8, %rcx
    jl      .vector_loop

.handle_remainder:
    # Handle leftover elements (n % 4)
    cmp     %r8, %rdi
    jle     .done

    # Load previous running sum (already in rax)
    # Process remaining elements scalar
    mov     %r8, %rcx
.align 16
.remainder_loop:
    mov     (%rsi,%rcx,8), %r9
    add     %r9, %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .remainder_loop
    jmp     .done

.scalar_loop:
    # Scalar implementation for n = 1..3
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
