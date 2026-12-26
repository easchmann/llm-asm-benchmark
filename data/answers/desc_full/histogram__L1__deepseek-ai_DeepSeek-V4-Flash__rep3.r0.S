.globl histogram
.text

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    push %rbx
    push %r12
    push %r13
    push %r14

    # Zero out hist array
    xor %eax, %eax
    mov %rdx, %r8          # nbins
    mov %rcx, %r9          # hist pointer
    test %r8, %r8
    je .Ldone_zero

    # Vectorized zeroing: zero 4 longs (32 bytes) at a time
    xor %r10d, %r10d
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_loop:
    cmp %r10, %r8
    jle .Lzero_check_remainder
    vmovdqu %ymm0, (%r9,%r10,8)
    add $4, %r10
    jmp .Lzero_loop

.Lzero_check_remainder:
    mov %r8, %r11
    sub %r10, %r11
    cmp $0, %r11
    je .Ldone_zero
    # Zero remaining elements scalar
.Lzero_scalar:
    movq $0, (%r9,%r10,8)
    inc %r10
    cmp %r10, %r8
    jg .Lzero_scalar

.Ldone_zero:

    # Process data
    mov %rdi, %rax         # n
    mov %rsi, %rbx         # data pointer
    mov %rdx, %r12         # nbins
    mov %rcx, %r13         # hist pointer

    # Simple scalar loop (we could vectorize but for simplicity)
    xor %r14, %r14         # i = 0
.Ldata_loop:
    cmp %r14, %rax
    jge .Ldone_data
    mov (%rbx,%r14,8), %r15  # data[i]
    incq (%r13,%r15,8)       # hist[data[i]]++
    inc %r14
    jmp .Ldata_loop

.Ldone_data:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size histogram, .-histogram
