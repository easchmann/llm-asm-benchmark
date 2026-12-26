    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    mov %rdi, %r13      # n
    mov %rsi, %r12      # data
    mov %rdx, %r14      # nbins
    mov %rcx, %rbx      # hist

    # Zero histogram using AVX2
    vpxor %ymm0, %ymm0, %ymm0      # ymm0 = 0
    xor %ecx, %ecx                 # i = 0
.Lzero_loop:
    lea 4(%rcx), %rdx              # rdx = i+4
    cmp %rdx, %r14                 # if nbins < i+4, go to remainder
    jl .Lzero_rem
    vmovdqu %ymm0, (%rbx, %rcx, 8) # store 4 longs
    add $4, %rcx
    jmp .Lzero_loop
.Lzero_rem:
    cmp %rcx, %r14                 # if i >= nbins, done
    jge .Lzero_done
.Lzero_scalar:
    movq $0, (%rbx, %rcx, 8)       # hist[i] = 0
    inc %rcx
    cmp %rcx, %r14
    jne .Lzero_scalar
.Lzero_done:

    # Count occurrences - process 4 at a time using AVX2
    xor %r15, %r15                 # i = 0
.Lcount_loop:
    lea 4(%r15), %rdx              # rdx = i+4
    cmp %rdx, %r13                 # if n < i+4, go to remainder
    jl .Lcount_rem

    # Load 4 data elements into ymm1
    vmovdqu (%r12, %r15, 8), %ymm1

    # Extract each 64-bit value
    vpextrq $0, %xmm1, %r8         # r8 = data[i]
    vpextrq $1, %xmm1, %r9         # r9 = data[i+1]
    vextracti128 $1, %ymm1, %xmm2  # xmm2 = high 128 bits
    vpextrq $0, %xmm2, %r10        # r10 = data[i+2]
    vpextrq $1, %xmm2, %r11        # r11 = data[i+3]

    # Increment histogram entries
    incq (%rbx, %r8, 8)
    incq (%rbx, %r9, 8)
    incq (%rbx, %r10, 8)
    incq (%rbx, %r11, 8)

    add $4, %r15
    jmp .Lcount_loop

.Lcount_rem:
    cmp %r15, %r13                 # if i >= n, done
    jge .Ldone
.Lcount_scalar:
    movq (%r12, %r15, 8), %rax     # load data[i]
    incq (%rbx, %rax, 8)           # hist[b]++
    inc %r15
    cmp %r15, %r13
    jne .Lcount_scalar

.Ldone:
    # Epilogue
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size histogram, .-histogram
