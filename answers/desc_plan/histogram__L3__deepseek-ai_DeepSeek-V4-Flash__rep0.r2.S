.globl histogram
histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers (safe across our code)
    movq %rdi, %r12      # n
    movq %rsi, %r8       # data pointer (we'll update this)
    movq %rdx, %r14      # nbins
    movq %rcx, %r15      # hist pointer

    # Zero out hist[0 .. nbins-1]
    movq %r15, %rdi      # destination = hist
    movq %r14, %r9       # count = nbins
    xorl %eax, %eax      # value = 0

    # Vector zero loop: 8 longs at a time if nbins >= 8
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmpq $8, %r9
    jb .Lzero_tail
    vmovdqu %ymm0, (%rdi)
    addq $32, %rdi
    subq $8, %r9
    jmp .Lzero_vec

.Lzero_tail:
    testq %r9, %r9
    je .Lzero_done
.Lzero_scalar:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %r9
    jne .Lzero_scalar
.Lzero_done:

    # Counting phase
    movq %r12, %rbx      # remaining elements for vector loop (initial = n)
    cmpq $8, %rbx
    jl .Ltail

.Lvector_loop:
    # Load 8 longs from data
    vmovdqu (%r8), %ymm0

    # Process each element separately using scalar increments
    # Element 0 (bits 0-63 of low 128)
    vmovq %xmm0, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Element 1
    vpextrq $1, %xmm0, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Element 2
    vpextrq $2, %xmm0, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Element 3
    vpextrq $3, %xmm0, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Extract high 128 bits of ymm0 to xmm1
    vextracti128 $1, %ymm0, %xmm1

    # Element 4
    vmovq %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Element 5
    vpextrq $1, %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Element 6
    vpextrq $2, %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Element 7
    vpextrq $3, %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Advance data pointer and loop counter
    addq $64, %r8        # 8 * 8 bytes = 64 bytes
    subq $8, %rbx
    cmpq $8, %rbx
    jge .Lvector_loop

.Ltail:
    movq %rbx, %r12      # remaining tail elements (0..7)
    testq %r12, %r12
    je .Ldone
.Ltail_loop:
    movq (%r8), %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)
    addq $8, %r8
    decq %r12
    jne .Ltail_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
