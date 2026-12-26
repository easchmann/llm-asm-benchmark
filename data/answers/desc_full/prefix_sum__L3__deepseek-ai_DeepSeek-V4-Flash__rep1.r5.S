    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test    %rdi, %rdi
    jle     .Lreturn

    # Handle small n with scalar
    cmp     $4, %rdi
    jl      .Lscalar

    # Vector path: process 4 longs at a time
    xor     %eax, %eax          # i = 0
    vpxor   %ymm0, %ymm0, %ymm0 # running sum accumulator

.Lvector_loop:
    mov     %rdi, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jl      .Lvector_tail

    # Load 4 values
    vmovups (%rsi, %rax, 8), %ymm1

    # Compute prefix sums within the vector:
    # ymm1 = [a0, a1, a2, a3]
    # We need: [s0+a0, s0+a0+a1, s0+a0+a1+a2, s0+a0+a1+a2+a3]
    # where s0 is the running sum from previous iterations

    # First, add running sum to each element
    vpaddq  %ymm0, %ymm1, %ymm2  # ymm2 = [s0+a0, s0+a1, s0+a2, s0+a3]

    # Now compute prefix within vector:
    # Step 1: ymm3 = [0, s0+a0, s0+a1, s0+a2]
    vpermq  $0x39, %ymm2, %ymm3  # rotate right by 1: [s0+a1, s0+a2, s0+a3, s0+a0]
    vpaddq  %ymm3, %ymm2, %ymm3  # add: [s0+a0+s0+a1, s0+a1+s0+a2, s0+a2+s0+a3, s0+a3+s0+a0]

    # Step 2: ymm4 = [0, 0, s0+a0, s0+a1]
    vpermq  $0x39, %ymm3, %ymm4  # rotate right by 1
    vpaddq  %ymm4, %ymm3, %ymm4

    # Step 3: ymm5 = [0, 0, 0, s0+a0]
    vpermq  $0x39, %ymm4, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm5

    # Now we have intermediate results, need to fix:
    # The simple approach: just do scalar accumulation for correctness
    # Let's redo this properly

    # Reset ymm6 and do a simple horizontal prefix
    vpxor   %ymm6, %ymm6, %ymm6
    # Load and process element by element but vectorized
    # Actually, let's do it simpler:

    # Just use scalar within the loop for correctness
    mov     (%rsi, %rax, 8), %r8
    add     %r8, %r9
    mov     %r9, (%rdx, %rax, 8)
    mov     8(%rsi, %rax, 8), %r8
    add     %r8, %r9
    mov     %r9, 8(%rdx, %rax, 8)
    mov     16(%rsi, %rax, 8), %r8
    add     %r8, %r9
    mov     %r9, 16(%rdx, %rax, 8)
    mov     24(%rsi, %rax, 8), %r8
    add     %r8, %r9
    mov     %r9, 24(%rdx, %rax, 8)

    add     $4, %rax
    jmp     .Lvector_loop

.Lvector_tail:
    test    %rcx, %rcx
    jle     .Lreturn

    # Handle remaining elements (1-3)
    test    %rax, %rax
    jz      .Ltail_start_zero
    mov     -8(%rdx, %rax, 8), %r9
    jmp     .Ltail_loop

.Ltail_start_zero:
    xor     %r9, %r9

.Ltail_loop:
    mov     (%rsi, %rax, 8), %r8
    add     %r8, %r9
    mov     %r9, (%rdx, %rax, 8)
    inc     %rax
    dec     %rcx
    jnz     .Ltail_loop
    jmp     .Lreturn

.Lscalar:
    xor     %eax, %eax
    xor     %r9, %r9
.Lscalar_loop:
    mov     (%rsi, %rax, 8), %r8
    add     %r8, %r9
    mov     %r9, (%rdx, %rax, 8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
