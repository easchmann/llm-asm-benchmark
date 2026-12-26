    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out
    # We need to compute prefix sum
    # s = 0
    # for i in 0..n: s += a[i]; out[i] = s

    # Since the prefix sum has sequential dependencies, we'll use a scalar loop
    # but we can potentially use vector loads to reduce memory operations

    xorl  %eax, %eax       # s = 0 (accumulator in rax)
    testq %rdi, %rdi
    jle   1f               # if n <= 0, done (but n >= 1 per spec)

    # Main loop: process 4 elements at a time using vector load, then scalar ops
    # This reduces the number of load instructions

    mov   %rdi, %rcx       # rcx = n (loop counter)

.Lloop_start:
    cmp   $4, %rcx
    jl    .Lscalar_loop    # if n < 4, go to scalar remainder

    # Vectorized load of 4 longs
    vmovdqu (%rsi), %ymm0

    # Extract and process each element sequentially
    # Element 0
    vmovq   %xmm0, %rax    # low 64 bits to rax
    mov     (%rsi), %r8    # a[0]
    add     %r8, %rax      # s += a[0]
    mov     %rax, (%rdx)   # out[0] = s

    # Element 1
    mov     8(%rsi), %r8   # a[1]
    add     %r8, %rax      # s += a[1]
    mov     %rax, 8(%rdx)  # out[1] = s

    # Element 2
    mov     16(%rsi), %r8  # a[2]
    add     %r8, %rax      # s += a[2]
    mov     %rax, 16(%rdx) # out[2] = s

    # Element 3
    mov     24(%rsi), %r8  # a[3]
    add     %r8, %rax      # s += a[3]
    mov     %rax, 24(%rdx) # out[3] = s

    add     $32, %rsi      # a += 32 bytes
    add     $32, %rdx      # out += 32 bytes
    sub     $4, %rcx       # n -= 4

    jmp   .Lloop_start

.Lscalar_loop:
    testq %rcx, %rcx
    jle   .Lend

.Lscalar_body:
    mov     (%rsi), %r8    # load a[i]
    add     %r8, %rax      # s += a[i]
    mov     %rax, (%rdx)   # out[i] = s
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jg    .Lscalar_body

.Lend:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
