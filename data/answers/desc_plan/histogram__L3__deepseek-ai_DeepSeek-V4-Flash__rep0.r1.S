.globl histogram
histogram:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12      # n
    movq %rsi, %r8       # data pointer
    movq %rdx, %r14      # nbins
    movq %rcx, %r15      # hist pointer

    # Zero out hist[0 .. nbins-1]
    movq %r15, %rdi      # destination = hist
    movq %r14, %r9       # count = nbins
    xorl %eax, %eax      # value = 0

    # Vector zero loop (8 at a time if nbins >= 8)
    vpxor %ymm0, %ymm0, %ymm0
    movq %r9, %r10
    andq $~7, %r10       # number of full 8-bin chunks (we ignore this, use r9 directly)
    # Actually, we just use r9, not r10; r10 is a temporary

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
    movq %r12, %rbx      # remaining elements for vector loop
    cmpq $8, %rbx
    jl .Ltail

.Lvector_loop:
    vmovdqu (%r8), %ymm0

    # Extract lower 128 bits (elements 0-3) and upper 128 bits (elements 4-7)
    vextracti128 $0, %ymm0, %xmm1
    vextracti128 $1, %ymm0, %xmm2

    # Process elements 0-3 from xmm1
    vpextrq $0, %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)
    vpextrq $1, %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)
    vpextrq $2, %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)
    vpextrq $3, %xmm1, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    # Process elements 4-7 from xmm2
    vpextrq $0, %xmm2, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)
    vpextrq $1, %xmm2, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)
    vpextrq $2, %xmm2, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)
    vpextrq $3, %xmm2, %rax
    leaq (%r15,%rax,8), %r13
    incl (%r13)

    addq $64, %r8
    subq $8, %rbx
    cmpq $8, %rbx
    jge .Lvector_loop

.Ltail:
    movq %rbx, %r12      # remaining tail elements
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
