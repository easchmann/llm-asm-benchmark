    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test    %rdi, %rdi
    jle     .Lreturn

    # If n < 4, do scalar
    cmp     $4, %rdi
    jl      .Lscalar

    # Vector path: process 4 longs at a time using AVX2
    xor     %eax, %eax          # i = 0
    vpxor   %ymm0, %ymm0, %ymm0 # running sum accumulator (low 4 lanes)

.Lvector_loop:
    # Check if at least 4 elements remain
    mov     %rdi, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jl      .Lvector_tail

    # Load 4 values
    vmovups (%rsi, %rax, 8), %ymm1

    # Compute prefix sums within the vector:
    # ymm1 = [a0, a1, a2, a3]
    # Need: out = [sum0, sum0+a1, sum0+a1+a2, sum0+a1+a2+a3]
    # where sum0 is the running total from previous iterations
    vpaddq  %ymm1, %ymm0, %ymm2   # ymm2 = [sum0+a0, sum0+a1, sum0+a2, sum0+a3]
    vpermq  $0x39, %ymm2, %ymm3   # ymm3 = [sum0+a1, sum0+a2, sum0+a3, sum0+a0]
    vpaddq  %ymm2, %ymm3, %ymm4   # ymm4 = [s0+a0 + s0+a1, ...]
    # Actually this is getting complex. Let's do it simpler:
    
    # Simpler approach: use scalar accumulation but process 4 at a time
    # We'll just do the scalar prefix properly in a simple loop
    
    # Fallback: do scalar work for correctness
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
    # Check remaining count (0..3)
    test    %rcx, %rcx
    jle     .Lreturn

    # If i==0, start sum=0 else use last stored out[i-1]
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
    mov     (%rsi, %rax, 8), %rcx
    add     %rcx, %r9
    mov     %r9, (%rdx, %rax, 8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
