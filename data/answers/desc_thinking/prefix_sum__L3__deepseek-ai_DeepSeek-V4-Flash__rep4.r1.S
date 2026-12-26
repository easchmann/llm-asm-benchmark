    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Use scalar path for very small sizes (n < 4)
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # Compute tail remainder = n % 4
    mov     %rdi, %rax
    and     $3, %rax                # remainder = n & 3

    # If remainder is 0, start vector loop from beginning
    test    %rax, %rax
    jz      .Lvector_prepare

    # Scalar process the first 'remainder' elements
    xor     %ecx, %ecx
    xor     %r8d, %r8d              # running sum
.Ltail_loop:
    mov     (%rsi,%rcx,8), %r9
    add     %r9, %r8
    mov     %r8, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rax, %rcx
    jl      .Ltail_loop

    # Now rcx = remainder, also acts as start offset for vector part
    # Also r8 = running sum after tail
    # Continue with vector processing from index rcx

    # Initialize vector accumulators from r8 (low 64-bit only)
    vmovq   %r8, %xmm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpinsrq $1, %r8, %xmm0, %xmm0
    vpinsrq $2, %r8, %xmm0, %xmm0
    vpinsrq $3, %r8, %xmm0, %xmm0
    vinserti128 $1, %xmm0, %ymm0, %ymm0   # broadcast r8 to all 4 lanes

    # rcx = remainder, will be used as offset
    jmp     .Lvector_loop

.Lvector_prepare:
    # No remainder: start from index 0
    xor     %ecx, %ecx
    vpxor   %ymm0, %ymm0, %ymm0          # running sum = 0

.Lvector_loop:
    # Load 4 longs from a + rcx*8
    vmovdqu (%rsi,%rcx,8), %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0          # add to running sum
    vmovdqu %ymm0, (%rdx,%rcx,8)         # store

    add     $4, %rcx
    cmp     %rdi, %rcx
    jl      .Lvector_loop

    # Done
    vzeroupper
    ret

.Lscalar_loop:
    xor     %eax, %eax
    xor     %r8d, %r8d
.Lscalar_inner:
    mov     (%rsi,%rax,8), %r9
    add     %r9, %r8
    mov     %r8, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_inner
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
