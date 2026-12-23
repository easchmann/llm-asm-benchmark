.globl prefix_sum
prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    xor %eax, %eax                    # i = 0
    xor %r8d, %r8d                    # sum = 0 (scalar)

    # Handle 4 elements at a time
    mov %rdi, %rcx
    shr $2, %rcx                      # number of 4-element chunks
    jz .Lloop_scalar

.Lloop_vector:
    # Scalar processing for each group of 4 - simple and correct
    mov (%rsi,%rax,8), %r9
    add %r8, %r9                      # out[0] = sum + a[0]
    mov %r9, (%rdx,%rax,8)
    
    mov 8(%rsi,%rax,8), %r10
    add %r9, %r10                     # out[1] = out[0] + a[1]
    mov %r10, 8(%rdx,%rax,8)
    
    mov 16(%rsi,%rax,8), %r11
    add %r10, %r11                    # out[2] = out[1] + a[2]
    mov %r11, 16(%rdx,%rax,8)
    
    mov 24(%rsi,%rax,8), %r12
    add %r11, %r12                    # out[3] = out[2] + a[3]
    mov %r12, 24(%rdx,%rax,8)
    
    mov %r12, %r8                     # update sum
    add $4, %rax
    dec %rcx
    jnz .Lloop_vector

.Lloop_scalar:
    # Handle remaining elements (0 to 3)
    mov %rdi, %rcx
    and $3, %rcx
    jz .Ldone
    
.Lscalar:
    mov (%rsi,%rax,8), %r9
    add %r9, %r8                      # sum += a[i]
    mov %r8, (%rdx,%rax,8)            # out[i] = sum
    inc %rax
    dec %rcx
    jnz .Lscalar

.Ldone:
    ret
