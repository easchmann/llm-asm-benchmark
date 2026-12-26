    .text
    .globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = data
    movq %rdx, %r14          # r14 = nbins
    movq %rcx, %r15          # r15 = hist

    # Zero histogram
    xorl %eax, %eax
    cmpq $0, %r14
    je .Lzero_done

    # Vector zeroing: 4 longs per ymm word (32 bytes)
    vpxor %ymm0, %ymm0, %ymm0
    xorl %eax, %eax          # index in elements
    leaq (%r15,%r14,8), %rbx # end pointer hist + nbins*8

.Lzero_loop:
    leaq (%r15,%rax,8), %rdx
    leaq 32(%rdx), %rsi
    cmpq %rbx, %rsi
    ja .Lzero_rem
    vmovdqu %ymm0, (%rdx)
    addq $4, %rax
    jmp .Lzero_loop

.Lzero_rem:
    # scalar zero remaining
.Lzero_rem_loop:
    leaq (%r15,%rax,8), %rdx
    cmpq %rbx, %rdx
    jae .Lzero_done
    movq $0, (%rdx)
    incq %rax
    jmp .Lzero_rem_loop
.Lzero_done:

    # Main counting loop
    movq $0, %rbx            # i = 0 (element index)
    movq %r12, %rax
    shrq $2, %rax            # vector_count = n >> 2
    testq %rax, %rax
    je .Lscalar_rem          # if zero, skip vector loop

    movq %rax, %rcx          # rcx = vector_count
    xorl %ebx, %ebx          # i = 0

.Lvector_loop:
    # load 4 longs from data[i]
    vmovdqu (%r13,%rbx,8), %ymm0

    # extract lane 0 (low 64 bits)
    vmovq %xmm0, %rax
    incq (%r15,%rax,8)

    # extract lane 1
    vpextrq $1, %xmm0, %rax
    incq (%r15,%rax,8)

    # extract high 128 bits
    vextracti128 $1, %ymm0, %xmm1
    vmovq %xmm1, %rax
    incq (%r15,%rax,8)

    vpextrq $1, %xmm1, %rax
    incq (%r15,%rax,8)

    addq $4, %rbx
    decq %rcx
    jnz .Lvector_loop

.Lscalar_rem:
    # remainder = n & 3
    movq %r12, %rcx
    andq $3, %rcx
    jz .Ldone

.Lscalar_loop:
    movq (%r13,%rbx,8), %rax
    incq (%r15,%rax,8)
    incq %rbx
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
