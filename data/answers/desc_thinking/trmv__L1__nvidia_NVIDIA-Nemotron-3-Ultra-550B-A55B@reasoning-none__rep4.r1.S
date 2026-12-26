.text
.global trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64 ABI:
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y

trmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14          # r14 = n (constant)
    movq %rsi, %r12          # r12 = L base (constant)
    movq %rdx, %r13          # r13 = x base (constant)
    movq %rcx, %r15          # r15 = y base (constant)

    xorl %eax, %eax
    movq %rax, %r10          # r10 = row index i = 0
    testq %r14, %r14
    jle .Ldone               # if n <= 0, nothing to do (n >= 1 per spec)

.Louter:
    # Compute base pointer for L[i][0] using constant n and L base
    movq %r10, %rax
    imulq %r14, %rax         # rax = i * n
    leaq (%r12,%rax,8), %rsi # rsi = &L[i][0] (row start)

    vxorpd %ymm0, %ymm0, %ymm0   # clear accumulator ymm0

    # Number of elements in this row = i+1
    movq %r10, %rax
    incq %rax                # rax = i+1
    movq %rax, %rcx          # rcx = count
    shrq $4, %rcx            # rcx = count / 4 (number of 4-element vectors)
    jz .Lscalar_loop

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%r13), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rsi
    addq $32, %r13
    decq %rcx
    jnz .Lvec_loop

    # Remainder elements (0..3)
    movq %rax, %rcx
    andq $3, %rcx
    jz .Lstore

.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmovsd (%r13), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq $8, %rsi
    addq $8, %r13
    decq %rcx
    jnz .Lscalar_loop

.Lstore:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r15)

    # Advance to next row: increment y pointer, reset x pointer, increment row index
    addq $8, %r15            # y++
    movq %rdx, %r13          # r13 = x base (reset for next row)
    incq %r10                # i++
    cmpq %r14, %r10
    jne .Louter

.Ldone:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmv, .-trmv
