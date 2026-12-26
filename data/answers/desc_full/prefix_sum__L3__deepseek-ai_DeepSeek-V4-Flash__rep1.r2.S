    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # System V: rdi = n, rsi = a, rdx = out
    test    %rdi, %rdi
    jle     .Lreturn            # n <= 0, just return

    # If n < 4, do scalar
    cmp     $4, %rdi
    jl      .Lscalar

    # AVX2 path: process 4 longs at a time
    xor     %eax, %eax          # i = 0
    vpxor   %ymm0, %ymm0, %ymm0 # running sum = 0

.Lvector_loop:
    # remaining = n - i
    mov     %rdi, %rcx
    sub     %rax, %rcx
    cmp     $4, %rcx
    jl      .Lvector_tail

    vmovups (%rsi, %rax, 8), %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovups %ymm0, (%rdx, %rax, 8)

    add     $4, %rax
    jmp     .Lvector_loop

.Lvector_tail:
    # rcx = remaining count (0..3)
    test    %rcx, %rcx
    jle     .Lreturn

    # Load last computed prefix sum (out[i-1]) if i > 0
    # If i == 0, start from 0
    test    %rax, %rax
    jz      .Lscalar_tail_start_zero

    # We have at least one vector chunk, so load out[i-1]
    mov     -8(%rdx, %rax, 8), %r8
    jmp     .Lscalar_tail_loop_start

.Lscalar_tail_start_zero:
    xor     %r8, %r8
    jmp     .Lscalar_tail_loop_start

.Lscalar_tail_loop_start:
    # rcx = remaining count
    # For each remaining element: sum = sum + a[i]; out[i] = sum
.Lscalar_tail_loop:
    mov     (%rsi, %rax, 8), %r9
    add     %r9, %r8
    mov     %r8, (%rdx, %rax, 8)
    inc     %rax
    dec     %rcx
    jnz     .Lscalar_tail_loop
    jmp     .Lreturn

.Lscalar:
    # full scalar for n < 4
    xor     %eax, %eax
    xor     %r8, %r8
.Lscalar_loop:
    mov     (%rsi, %rax, 8), %rcx
    add     %rcx, %r8
    mov     %r8, (%rdx, %rax, 8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
