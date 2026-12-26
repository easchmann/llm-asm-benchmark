.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    push %rbx                     # Save callee-saved register

    # Arguments per System V AMD64 ABI:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    mov %rdi, %r9                 # r9 = n (constant)
    mov %rsi, %r10                # r10 = sorted (constant base pointer)
    mov %rcx, %r11                # r11 = keys pointer (will advance)
    # r8 = idx pointer (will advance)
    # rdx = q counter (will decrement)

    test %rdx, %rdx
    jz 1f                         # If q == 0, nothing to do (q>=1 per spec)

outer_loop:
    mov (%r11), %rax              # Load current key into rax

    # Binary search for lower bound of key in sorted[0..n-1]
    xor %rcx, %rcx                # low = 0
    mov %r9, %rsi                 # high = n

bs_loop:
    cmp %rcx, %rsi                # Compare low and high
    jge bs_done                   # If low >= high, search finished

    mov %rcx, %rdi                # mid = low
    add %rsi, %rdi                # mid += high
    shr %rdi                      # mid = (low + high) / 2  (unsigned shift, works for non-negative)

    mov (%r10, %rdi, 8), %rbx     # Load sorted[mid] into rbx

    # We want to find first element >= key.
    # If key > sorted[mid], search right half: low = mid + 1.
    # Else (key <= sorted[mid]), search left half: high = mid.
    cmp %rax, %rbx                # rbx - rax = sorted[mid] - key
    jl key_greater                # If sorted[mid] < key (i.e., key > sorted[mid]), go right

    # key <= sorted[mid]: high = mid
    mov %rdi, %rsi
    jmp bs_loop

key_greater:
    # key > sorted[mid]: low = mid + 1
    lea 1(%rdi), %rcx
    jmp bs_loop

bs_done:
    mov %rcx, (%r8)               # Store lower bound index to idx

    add $8, %r11                  # Advance keys pointer
    add $8, %r8                   # Advance idx pointer
    dec %rdx                      # Decrement q counter
    jnz outer_loop                # Loop until all keys processed

1:
    pop %rbx                      # Restore callee-saved register
    ret
.size lower_bound, .-lower_bound
