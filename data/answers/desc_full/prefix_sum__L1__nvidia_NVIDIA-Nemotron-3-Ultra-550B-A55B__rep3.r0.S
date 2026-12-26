.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    pushq %r12                    # Save callee-saved register
    xorq %rax, %rax               # sum = 0
    xorq %r8, %r8                 # i = 0
    movq %rdi, %rcx               # rcx = n
    subq $3, %rcx                 # rcx = n - 3 (limit for 4-element loop)
    jle .Ltail_check              # If n <= 3, skip vectorized loop

    .p2align 4                    # Align loop entry
.Lloop4:
    movq (%rsi,%r8,8), %r9        # Load a[i]
    movq 8(%rsi,%r8,8), %r10      # Load a[i+1]
    movq 16(%rsi,%r8,8), %r11     # Load a[i+2]
    movq 24(%rsi,%r8,8), %r12     # Load a[i+3]
    prefetcht0 64(%rsi,%r8,8)     # Prefetch next cache line

    addq %r9, %rax                # sum += a[i]
    movq %rax, (%rdx,%r8,8)       # out[i] = sum
    addq %r10, %rax               # sum += a[i+1]
    movq %rax, 8(%rdx,%r8,8)      # out[i+1] = sum
    addq %r11, %rax               # sum += a[i+2]
    movq %rax, 16(%rdx,%r8,8)     # out[i+2] = sum
    addq %r12, %rax               # sum += a[i+3]
    movq %rax, 24(%rdx,%r8,8)     # out[i+3] = sum

    addq $4, %r8                  # i += 4
    cmpq %r8, %rcx                # Compare i with n-3
    jl .Lloop4                    # Loop while i < n-3

.Ltail_check:
    cmpq %r8, %rdi                # Compare i with n
    jge .Ldone                    # If i >= n, we are done

.Ltail:                           # Scalar tail loop for remaining 0-3 elements
    movq (%rsi,%r8,8), %r9        # Load a[i]
    addq %r9, %rax                # sum += a[i]
    movq %rax, (%rdx,%r8,8)       # out[i] = sum
    incq %r8                      # i++
    cmpq %r8, %rdi                # Compare i with n
    jl .Ltail                     # Loop while i < n

.Ldone:
    popq %r12                     # Restore callee-saved register
    ret
.size prefix_sum, .-prefix_sum
