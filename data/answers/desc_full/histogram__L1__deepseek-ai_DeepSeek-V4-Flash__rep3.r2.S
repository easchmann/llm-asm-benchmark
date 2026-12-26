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
    # while (r10 + 4 <= r8) zero 4 longs
    lea 4(%r10), %r11
    cmp %r11, %r8
    jl .Lzero_check_remainder
    vmovdqu %ymm0, (%r9,%r10,8)
    add $4, %r10
    jmp .Lzero_loop

.Lzero_check_remainder:
    # while (r10 < r8) zero 1 long
    cmp %r10, %r8
    jle .Ldone_zero
    movq $0, (%r9,%r10,8)
    inc %r10
    jmp .Lzero_check_remainder

.Ldone_zero:

    # Process data
    mov %rdi, %rax         # n
    mov %rsi, %rbx         # data pointer
    mov %rdx, %r12         # nbins
    mov %rcx, %r13         # hist pointer

    # Simple scalar loop
    xor %r14, %r14         # i = 0
.Ldata_loop:
    cmp %r14, %rax
    jle .Ldone_data
    mov (%rbx,%r14,8), %r11  # data[i]  -- using caller-saved r11
    incq (%r13,%r11,8)       # hist[data[i]]++
    inc %r14
    jmp .Ldata_loop

.Ldone_data:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size histogram, .-histogram
