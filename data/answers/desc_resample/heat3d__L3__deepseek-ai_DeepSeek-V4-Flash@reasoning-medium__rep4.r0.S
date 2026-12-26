    .text
    .globl heat3d
heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r14        # tsteps
    movq %rsi, %r12        # n
    movq %rdx, %r15        # A
    movq %rcx, %rbx        # B

    # Compute n2 = n * n
    movq %r12, %r13
    imulq %r12, %r13

    # interior_max = n - 2
    movq %r12, %r11
    subq $2, %r11

    # Outer loop over tsteps
1:
    # Phase 1: A -> B
    movq $1, %r8           # i = 1
10:
    cmpq %r11, %r8
    jg 10f                 # if i > n-2, exit
    movq %r8, %r10
    imulq %r13, %r10       # i*n2

    movq $1, %r9           # j = 1
20:
    cmpq %r11, %r9
    jg 20f
    movq %r10, %rdi        # i*n2
    movq %r9, %rax
    imulq %r12, %rax       # j*n
    addq %rax, %rdi        # base offset for (i,j)

    movq $1, %rcx          # k = 1
30:
    cmpq %r11, %rcx
    jg 30f
    leaq (%rdi,%rcx), %rsi # offset = base + k

    # Load A values
    movsd (%r15,%rsi,8), %xmm0   # cur
    movq %rsi, %rax
    subq %r13, %rax
    movsd (%r15,%rax,8), %xmm1   # A[i-1,j,k]
    movq %rsi, %rax
    addq %r13, %rax
    movsd (%r15,%rax,8), %xmm2   # A[i+1,j,k]
    movq %rsi, %rax
    subq %r12, %rax
    movsd (%r15,%rax,8), %xmm3   # A[i,j-1,k]
    movq %rsi, %rax
    addq %r12, %rax
    movsd (%r15,%rax,8), %xmm4   # A[i,j+1,k]
    leaq -1(%rsi), %rax
    movsd (%r15,%rax,8), %xmm5   # A[i,j,k-1]
    leaq 1(%rsi), %rax
    movsd (%r15,%rax,8), %xmm6   # A[i,j,k+1]

    # sum = xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    # new = 0.25 * cur + 0.125 * sum
    movsd .LC0(%rip), %xmm7   # 0.25
    mulsd %xmm7, %xmm0        # cur * 0.25
    movsd .LC1(%rip), %xmm7   # 0.125
    mulsd %xmm1, %xmm7        # sum * 0.125
    addsd %xmm7, %xmm0        # new value

    # Store to B
    movsd %xmm0, (%rbx,%rsi,8)

    inc %rcx
    jmp 30b
30:
    inc %r9
    jmp 20b
20:
    inc %r8
    jmp 10b
10:

    # Phase 2: B -> A
    movq $1, %r8           # i = 1
40:
    cmpq %r11, %r8
    jg 40f
    movq %r8, %r10
    imulq %r13, %r10

    movq $1, %r9           # j = 1
50:
    cmpq %r11, %r9
    jg 50f
    movq %r10, %rdi
    movq %r9, %rax
    imulq %r12, %rax
    addq %rax, %rdi

    movq $1, %rcx          # k = 1
60:
    cmpq %r11, %rcx
    jg 60f
    leaq (%rdi,%rcx), %rsi

    # Load B values
    movsd (%rbx,%rsi,8), %xmm0   # cur
    movq %rsi, %rax
    subq %r13, %rax
    movsd (%rbx,%rax,8), %xmm1   # B[i-1,j,k]
    movq %rsi, %rax
    addq %r13, %rax
    movsd (%rbx,%rax,8), %xmm2   # B[i+1,j,k]
    movq %rsi, %rax
    subq %r12, %rax
    movsd (%rbx,%rax,8), %xmm3   # B[i,j-1,k]
    movq %rsi, %rax
    addq %r12, %rax
    movsd (%rbx,%rax,8), %xmm4   # B[i,j+1,k]
    leaq -1(%rsi), %rax
    movsd (%rbx,%rax,8), %xmm5   # B[i,j,k-1]
    leaq 1(%rsi), %rax
    movsd (%rbx,%rax,8), %xmm6   # B[i,j,k+1]

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    movsd .LC0(%rip), %xmm7   # 0.25
    mulsd %xmm7, %xmm0
    movsd .LC1(%rip), %xmm7   # 0.125
    mulsd %xmm1, %xmm7
    addsd %xmm7, %xmm0

    # Store to A
    movsd %xmm0, (%r15,%rsi,8)

    inc %rcx
    jmp 60b
60:
    inc %r9
    jmp 50b
50:
    inc %r8
    jmp 40b
40:

    dec %r14
    jnz 1b

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
.LC0:
    .double 0.25
.LC1:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
