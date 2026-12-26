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
    
    mov %rcx, %r12            # r12 = hist base
    mov %rdx, %rbx            # rbx = nbins
    
    # Zero all bins using AVX2
    vpxor %ymm0, %ymm0, %ymm0
    mov %rbx, %r13            # r13 = nbins (copy)
    mov %r12, %r14            # r14 = hist pointer for zeroing
    
    # Zero 8 longs at a time
    mov %r13, %rax
    shr $3, %rax              # number of 32-byte chunks
    test %rax, %rax
    jz .Lzero_rem
.Lzero_chunks:
    vmovdqu %ymm0, (%r14)
    add $32, %r14
    dec %rax
    jnz .Lzero_chunks
    
.Lzero_rem:
    # Handle remaining 0-7 elements
    mov %r13, %rax
    and $7, %rax
    test %rax, %rax
    jz .Ldone_zero
.Lzero_rem_loop:
    movq $0, (%r14)
    add $8, %r14
    dec %rax
    jnz .Lzero_rem_loop

.Ldone_zero:
    # Process data
    mov %rdi, %rcx            # rcx = n (loop counter)
    mov %rsi, %rdx            # rdx = data pointer
    
.Lloop:
    test %rcx, %rcx
    jz .Ldone
    mov (%rdx), %r8           # r8 = data[i]
    mov (%r12,%r8,8), %r9     # hist[data[i]]
    add $1, %r9
    mov %r9, (%r12,%r8,8)     # hist[data[i]]++
    add $8, %rdx
    dec %rcx
    jmp .Lloop

.Ldone:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size histogram, .-histogram
