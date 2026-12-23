.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # System V AMD64 ABI: rdi=n, rsi=a, rdx=out
    # All registers used are caller-saved (rax, rcx, r8, r9, r10, r11)
    
    xorq    %rax, %rax            # sum = 0
    xorq    %r8, %r8              # i = 0
    movq    %rdi, %rcx            # rcx = n
    subq    $4, %rcx              # rcx = n - 4
    jl      .Ltail                # if n < 4, skip vectorized loop

    .p2align 4
.Lvec_loop:
    # Load 4 elements
    movq    (%rsi,%r8,8), %r9     # a[i]
    movq    8(%rsi,%r8,8), %r10   # a[i+1]
    movq    16(%rsi,%r8,8), %r11  # a[i+2]
    movq    24(%rsi,%r8,8), %rcx  # a[i+3] (reuse rcx as temp)
    prefetcht0 64(%rsi,%r8,8)     # Prefetch next cache line

    # Compute prefix sums for this chunk
    addq    %r9, %rax             # sum += a[i]
    movq    %rax, (%rdx,%r8,8)    # out[i] = sum
    addq    %r10, %rax            # sum += a[i+1]
    movq    %rax, 8(%rdx,%r8,8)   # out[i+1] = sum
    addq    %r11, %rax            # sum += a[i+2]
    movq    %rax, 16(%rdx,%r8,8)  # out[i+2] = sum
    addq    %rcx, %rax            # sum += a[i+3]
    movq    %rax, 24(%rdx,%r8,8)  # out[i+3] = sum

    addq    $4, %r8               # i += 4
    movq    %rdi, %rcx            # rcx = n
    subq    $4, %rcx              # rcx = n - 4
    cmpq    %r8, %rcx             # Compare i with n-4
    jge     .Lvec_loop            # Loop while i <= n-4

.Ltail:
    # Scalar loop for remaining 0-3 elements
    cmpq    %r8, %rdi             # Compare i with n
    jle     .Ldone                # If i >= n, done
    
    movq    (%rsi,%r8,8), %r9     # Load a[i]
    addq    %r9, %rax             # sum += a[i]
    movq    %rax, (%rdx,%r8,8)    # out[i] = sum
    incq    %r8                   # i++
    jmp     .Ltail                # Continue tail loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
