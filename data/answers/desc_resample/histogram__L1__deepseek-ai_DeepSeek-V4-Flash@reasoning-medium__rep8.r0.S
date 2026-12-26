/* histogram: set hist to zero and count occurrences */
.text
.globl histogram
histogram:
    # Save original hist pointer in r10
    mov %rcx, %r10

    # Zero the histogram array
    xor %eax, %eax          # zero rax (for scalar store)
    vpxor %ymm0, %ymm0, %ymm0  # zero ymm0

    mov %rdx, %r9           # r9 = nbins
    shr $2, %r9             # r9 = nbins / 4
    test %r9, %r9
    jz .Lzero_rem_scalar
.Lzero_chunks:
    vmovdqu %ymm0, (%rcx)   # store 4 longs
    add $32, %rcx
    dec %r9
    jnz .Lzero_chunks
.Lzero_rem_scalar:
    mov %rdx, %r9
    and $3, %r9             # remainder = nbins % 4
    test %r9, %r9
    jz .Lzero_done
.Lzero_rem_loop:
    mov %rax, (%rcx)        # store zero
    add $8, %rcx
    dec %r9
    jnz .Lzero_rem_loop
.Lzero_done:

    # Process data array
    # rsi = data pointer
    # rdi = n
    # r10 = hist base

    mov %rdi, %r8           # r8 = n
    and $3, %r8             # r8 = n % 4 (remainder)
    shr $2, %rdi            # rdi = n / 4 (block count)

    test %rdi, %rdi
    jz .Lscalar_loop

.Lunrolled_loop:
    # Load 4 indices
    mov (%rsi), %rax
    mov 8(%rsi), %rcx
    mov 16(%rsi), %rdx
    mov 24(%rsi), %r11

    # Increment hist for each
    lea (%r10,%rax,8), %r9
    incq (%r9)
    lea (%r10,%rcx,8), %r9
    incq (%r9)
    lea (%r10,%rdx,8), %r9
    incq (%r9)
    lea (%r10,%r11,8), %r9
    incq (%r9)

    add $32, %rsi
    dec %rdi
    jnz .Lunrolled_loop

.Lscalar_loop:
    test %r8, %r8
    jz .Ldone
.Lscalar_iter:
    mov (%rsi), %rax
    lea (%r10,%rax,8), %r9
    incq (%r9)
    add $8, %rsi
    dec %r8
    jnz .Lscalar_iter

.Ldone:
    ret
