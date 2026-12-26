.globl prefix_sum
.type prefix_sum, @function
.text

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    testq %rdi, %rdi
    jle .Ldone

    # if n < 8, scalar path
    cmpq $8, %rdi
    jl .Lscalar

    # vector path: process 8 elements per iteration (AVX2)
    xorl %ecx, %ecx                  # i = 0
    vpxor %ymm0, %ymm0, %ymm0        # running sum = 0

.Lvector_loop:
    # check if at least 8 elements remain: i + 8 <= n
    leaq 8(%rcx), %rax
    cmpq %rax, %rdi
    jl .Ltail

    vmovdqu (%rsi,%rcx,8), %ymm1     # load 8 a[i..i+7]
    vpaddq %ymm1, %ymm0, %ymm0       # add to running sum
    vmovdqu %ymm0, (%rdx,%rcx,8)     # store to out[i..i+7]
    addq $8, %rcx
    jmp .Lvector_loop

.Ltail:
    # handle remaining elements (0..7)
    cmpq %rcx, %rdi
    jle .Ldone

    # continue sum from last fully stored element (out[rcx-1])
    movq -8(%rdx,%rcx,8), %rax
.Ltail_loop:
    movq (%rsi,%rcx,8), %r8
    addq %r8, %rax
    movq %rax, (%rdx,%rcx,8)
    incq %rcx
    cmpq %rcx, %rdi
    jg .Ltail_loop
    jmp .Ldone

.Lscalar:
    # scalar path for n < 8
    xorl %ecx, %ecx
    xorl %r8d, %r8d                  # sum = 0
.Lscalar_loop:
    movq (%rsi,%rcx,8), %rax
    addq %rax, %r8
    movq %r8, (%rdx,%rcx,8)
    incq %rcx
    cmpq %rcx, %rdi
    jg .Lscalar_loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
