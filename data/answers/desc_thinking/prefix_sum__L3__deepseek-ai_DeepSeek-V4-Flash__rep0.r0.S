    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Handle n == 1 as a simple scalar case
    cmpq $1, %rdi
    jne .Lloop_init

    movq (%rsi), %rax
    movq %rax, (%rdx)
    ret

.Lloop_init:
    # We'll process 4 elements at a time with AVX2
    xorl %eax, %eax               # index i = 0
    vpxor %ymm0, %ymm0, %ymm0     # running sum = 0

    # Check if we have at least 4 elements
    cmpq $4, %rdi
    jl .Lscalar_loop

    # Process in blocks of 4 while n - i >= 4
    leaq -4(%rdi), %rcx           # limit for vector loop = n-4
.Lvector_loop:
    vmovdqu (%rsi,%rax,8), %ymm1
    vpaddq %ymm1, %ymm0, %ymm0     # ymm0 = previous + current
    vmovdqu %ymm0, (%rdx,%rax,8)

    addq $4, %rax
    cmpq %rcx, %rax
    jbe .Lvector_loop

    # Now handle remaining elements (0-3)
    cmpq %rdi, %rax
    je .Ldone

.Lscalar_loop:
    movq (%rsi,%rax,8), %rcx
    addq %rcx, %ymm0               # add scalar to low 64 bits of ymm0
    vmovq %xmm0, (%rdx,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret
