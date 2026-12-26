.globl axpy
.text

axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    xorl %eax, %eax              # i = 0

    # Check if n >= 4
    cmpq $4, %rdi
    jb .Lscalar_only             # if n < 4, scalar loop

    # Process 4 elements at a time
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # y[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2 # y += a*x  (dest = src1*src2 + dest)
    vmovupd %ymm2, (%rdx,%rax,8)
    addq $4, %rax
    cmpq %rdi, %rax
    jbe .Lvector_loop              # use jbe instead of jb to continue correctly

    # Handle remainder (0..3 elements)
    cmpq %rax, %rdi
    je .Ldone
    jmp .Lremainder

.Lscalar_only:
    # n < 4, just scalar loop
.Lscalar_loop:
    cmpq %rdi, %rax
    je .Ldone
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2  # y += a*x
    movsd %xmm2, (%rdx,%rax,8)
    incq %rax
    jmp .Lscalar_loop

.Lremainder:
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    movsd %xmm2, (%rdx,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jb .Lremainder

.Ldone:
    ret
