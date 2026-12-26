    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Save callee-saved registers we use (none here)
    # We'll keep all state in caller-saved: rax, rcx, r8, r9, r10, r11

    # Handle n < 4 with scalar
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # Compute main vector count and remainder
    mov     %rdi, %rax
    and     $3, %rax            # remainder = n & 3
    mov     %rdi, %rcx
    sub     %rax, %rcx          # rcx = n - remainder (main vector count)

    # If remainder == 0, start directly at vector loop with sum=0
    test    %rax, %rax
    jz      .Lvector_prepare_main

    # Scalar process first 'remainder' elements
    xor     %r8d, %r8d          # running sum = 0
    xor     %r9d, %r9d          # index
.Lremainder_loop:
    mov     (%rsi,%r9,8), %r10
    add     %r10, %r8
    mov     %r8, (%rdx,%r9,8)
    inc     %r9
    cmp     %rax, %r9
    jl      .Lremainder_loop

    # Now r9 = remainder, r8 = sum after remainder
    # Continue vector processing from index r9
    # Set up vector start sum = r8 broadcast
    vmovq   %r8, %xmm0
    vpbroadcastq %xmm0, %ymm0      # broadcast r8 to all 4 lanes

    mov     %r9, %rcx              # start index for vector loop
    jmp     .Lvector_loop

.Lvector_prepare_main:
    # No remainder: start from 0 with sum=0
    xor     %ecx, %ecx
    vpxor   %ymm0, %ymm0, %ymm0    # zero sum

.Lvector_loop:
    # Load 4 longs from a + rcx*8
    vmovdqu (%rsi,%rcx,8), %ymm2

    # Extract each lane to scalar registers (caller-saved)
    vpextrq $0, %xmm2, %r10
    vpextrq $1, %xmm2, %r11
    vpextrq $2, %xmm2, %r12
    vpextrq $3, %xmm2, %r13

    # Compute prefix sums using scalar
    add     %r10, %r8
    mov     %r8, (%rdx,%rcx,8)
    add     %r11, %r8
    mov     %r8, 8(%rdx,%rcx,8)
    add     %r12, %r8
    mov     %r8, 16(%rdx,%rcx,8)
    add     %r13, %r8
    mov     %r8, 24(%rdx,%rcx,8)

    add     $4, %rcx
    cmp     %rdi, %rcx
    jl      .Lvector_loop

    # Cleanup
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
