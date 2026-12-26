.globl histogram
.type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    push %rbp
    mov %rsp, %rbp

    # Zero out the histogram
    xor %r8, %r8          # r8 = index for zeroing
.Lzero:
    movq $0, (%rcx, %r8, 8)
    inc %r8
    cmp %rdx, %r8
    jl .Lzero

    # Set up pointers
    mov %rdi, %r9         # r9 = n (remaining count)
    xor %r10, %r10        # r10 = index into data

    # If n < 8, just use scalar loop
    cmp $8, %r9
    jl .Lscalar

.Lvector:
    # Process 8 elements at a time
    vmovdqu (%rsi, %r10, 8), %ymm0

    # Extract and increment each value
    vpextrq $0, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $1, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $2, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $3, %xmm0, %rax
    incq (%rcx, %rax, 8)

    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rax
    incq (%rcx, %rax, 8)
    vpextrq $1, %xmm1, %rax
    incq (%rcx, %rax, 8)
    vpextrq $2, %xmm1, %rax
    incq (%rcx, %rax, 8)
    vpextrq $3, %xmm1, %rax
    incq (%rcx, %rax, 8)

    add $8, %r10
    sub $8, %r9
    cmp $8, %r9
    jge .Lvector

.Lscalar:
    # Handle remaining elements (0 to 7)
    test %r9, %r9
    jz .Ldone
.Lscalar_loop:
    mov (%rsi, %r10, 8), %rax
    incq (%rcx, %rax, 8)
    inc %r10
    dec %r9
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    pop %rbp
    ret
.size histogram, .-histogram
