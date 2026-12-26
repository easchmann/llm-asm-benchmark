.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov %rdi, %rcx            # rcx = n (preserve original count)
    xor %rax, %rax            # rax = running sum = 0
    test %rcx, %rcx
    jz .Lend                  # if n == 0 return (though n >= 1 per spec)

    mov %rcx, %r8
    shr $2, %r8               # r8 = n / 4 (number of 4-element chunks)
    jz .Ltail                 # if n < 4, skip vectorized loop

.Lloop4:
    # Load 4 elements from a
    mov (%rsi), %r9
    mov 8(%rsi), %r10
    mov 16(%rsi), %r11
    mov 24(%rsi), %rdi        # rdi is caller-saved, safe to use as temporary

    # Compute prefix sums for this chunk
    add %r9, %rax
    mov %rax, (%rdx)
    add %r10, %rax
    mov %rax, 8(%rdx)
    add %r11, %rax
    mov %rax, 16(%rdx)
    add %rdi, %rax
    mov %rax, 24(%rdx)

    # Advance pointers
    add $32, %rsi
    add $32, %rdx

    dec %r8
    jnz .Lloop4

.Ltail:
    # Process remaining 0-3 elements
    mov %rcx, %r8
    and $3, %r8               # r8 = n % 4
    jz .Lend

.Ltail_loop:
    mov (%rsi), %r9
    add %r9, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %r8
    jnz .Ltail_loop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
