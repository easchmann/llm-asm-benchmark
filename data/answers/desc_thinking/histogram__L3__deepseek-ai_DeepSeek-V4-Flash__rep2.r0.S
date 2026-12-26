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
    test %rdx, %rdx
    jle .Ldone
    xor %eax, %eax
.Lzero:
    movq $0, (%rcx, %rax, 8)
    inc %rax
    cmp %rdx, %rax
    jl .Lzero

    # If n is small, use scalar loop
    cmp $8, %rdi
    jl .Lscalar

    # Vectorized version with AVX2
    xor %r8, %r8          # r8 = index into data
    xor %r9, %r9          # r9 = index into hist (for clearing)
    mov $0, %r10          # r10 = remainder counter for tail

.Lvector:
    # Process 8 elements at a time
    cmp $8, %rdi
    jl .Ltail

    # Load 8 longs from data
    vmovdqu (%rsi, %r8, 8), %ymm0

    # Unpack and increment each bin
    # We will extract each lane, and add to hist
    vpextrq $0, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $1, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $2, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $3, %xmm0, %rax
    incq (%rcx, %rax, 8)

    vextracti128 $1, %ymm0, %xmm0
    vpextrq $0, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $1, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $2, %xmm0, %rax
    incq (%rcx, %rax, 8)
    vpextrq $3, %xmm0, %rax
    incq (%rcx, %rax, 8)

    add $8, %r8
    sub $8, %rdi
    jmp .Lvector

.Ltail:
    # Scalar loop for remaining elements
    cmp $0, %rdi
    je .Ldone

.Lscalar:
    mov (%rsi, %r8, 8), %rax
    incq (%rcx, %rax, 8)
    inc %r8
    dec %rdi
    jne .Lscalar

.Ldone:
    vzeroupper
    pop %rbp
    ret
.size histogram, .-histogram
