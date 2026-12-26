.section .text
.balign 16
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # System V AMD64 ABI:
    #   RDI = n (long)
    #   RSI = a (const long *)
    #   RDX = out (long *)
    # n >= 1, a and out do not overlap

    mov     %rdx, %r8              # R8 = out pointer
    xor     %rax, %rax             # RAX = running sum = 0
    mov     %rdi, %rcx             # RCX = n (loop counter)

    # Process 4 elements per iteration to reduce loop overhead
    shr     $2, %rcx               # RCX = n / 4
    jz      .Lscalar_tail          # If n < 4, skip vector loop

    .p2align 4
.Lloop4:
    # Iteration 1
    mov     (%rsi), %rdx
    add     %rax, %rdx
    mov     %rdx, (%r8)
    mov     %rdx, %rax
    # Iteration 2
    mov     8(%rsi), %rdx
    add     %rax, %rdx
    mov     %rdx, 8(%r8)
    mov     %rdx, %rax
    # Iteration 3
    mov     16(%rsi), %rdx
    add     %rax, %rdx
    mov     %rdx, 16(%r8)
    mov     %rdx, %rax
    # Iteration 4
    mov     24(%rsi), %rdx
    add     %rax, %rdx
    mov     %rdx, 24(%r8)
    mov     %rdx, %rax

    add     $32, %rsi              # a += 4 * 8
    add     $32, %r8               # out += 4 * 8
    dec     %rcx
    jnz     .Lloop4

.Lscalar_tail:
    # Handle remaining 0-3 elements
    and     $3, %rdi               # RDI = n % 4
    jz      .Lreturn

.Ltail_loop:
    mov     (%rsi), %rdx
    add     %rax, %rdx
    mov     %rdx, (%r8)
    mov     %rdx, %rax
    add     $8, %rsi
    add     $8, %r8
    dec     %rdi
    jnz     .Ltail_loop

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
