    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rcx, %r15            # r15 = hist base
    mov %rdx, %rbx            # rbx = nbins

    # Zero all bins using AVX2
    xor %eax, %eax
    mov %rbx, %r8
    shr $3, %r8               # number of 32-byte chunks (8 longs each)
    vpxor %ymm0, %ymm0, %ymm0
    mov %r15, %r9             # r9 = hist pointer for zeroing
    
    test %r8, %r8
    jz .Lzero_rem
.Lzero_chunks:
    vmovdqu %ymm0, (%r9)
    add $32, %r9
    dec %r8
    jnz .Lzero_chunks

.Lzero_rem:
    # Handle remaining 0-7 elements
    mov %rbx, %r8
    and $7, %r8
.Lzero_rem_loop:
    test %r8, %r8
    jz .Ldone_zero
    movq $0, (%r9)
    add $8, %r9
    dec %r8
    jmp .Lzero_rem_loop

.Ldone_zero:
    # Process data
    mov %rdi, %rcx            # rcx = n (loop counter)
    mov %rsi, %rdx            # rdx = data pointer
    
.Lloop:
    test %rcx, %rcx
    jz .Ldone
    mov (%rdx), %r10          # r10 = data[i]
    mov (%r15,%r10,8), %r11   # hist[data[i]]
    add $1, %r11
    mov %r11, (%r15,%r10,8)   # hist[data[i]]++
    add $8, %rdx
    dec %rcx
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size histogram, .-histogram
