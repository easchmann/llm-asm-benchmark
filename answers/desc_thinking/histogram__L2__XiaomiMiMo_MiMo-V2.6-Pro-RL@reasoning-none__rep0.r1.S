.globl histogram
.text

# rdi = n
# rsi = data
# rdx = nbins
# rcx = hist
histogram:
    pushq %rbx

    # Save hist pointer
    # rcx = hist
    # rdx = nbins

    # --- Zero out hist ---
    mvq_not_used:
    movq %rdx, %rax
    movq %rcx, %r8

    cmpq $4, %rax
    jl .Lzero_tail

    vpxor %ymm0, %ymm0, %ymm0
.Lzero_loop:
    vmovdqu %ymm0, (%r8)
    addq $32, %r8
    subq $4, %rax
    cmpq $4, %rax
    jge .Lzero_loop

.Lzero_tail:
    testq %rax, %rax
    jz .Lzero_done
.Lzero_tail_loop:
    movq $0, (%r8)
    addq $8, %r8
    decq %rax
    jnz .Lzero_tail_loop

.Lzero_done:
    # --- Increment counts ---
    testq %rdi, %rdi
    jz .Ldone

    xorq %r8, %r8          # processed counter

    cmpq $4, %rdi
    jl .Lscalar_start

    movq %rdi, %rbx
    subq $3, %rbx          # loop while r8 < n-3

.Lvec_loop:
    vmovdqu (%rsi, %r8, 8), %ymm1

    vextracti128 $0, %ymm1, %xmm2
    vextracti128 $1, %ymm1, %xmm3

    vpextrq $0, %xmm2, %r9
    vpextrq $1, %xmm2, %r10
    vpextrq $0, %xmm3, %r11
    vpextrq $1, %xmm3, %rax

    addq $1, (%rcx, %r9, 8)
    addq $1, (%rcx, %r10, 8)
    addq $1, (%rcx, %r11, 8)
    addq $1, (%rcx, %rax, 8)

    addq $4, %r8
    cmpq %rbx, %r8
    jl .Lvec_loop

.Lscalar_start:
    movq %rdi, %rax
    subq %r8, %rax
    testq %rax, %rax
    jz .Ldone

.Lscalar_loop:
    movq (%rsi, %r8, 8), %r9
    addq $1, (%rcx, %r9, 8)
    incq %r8
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
