    .text
    .globl atax
    .type atax, @function
atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %rbx      # m
    movq %rsi, %r12      # n
    movq %rdx, %r13      # A
    movq %rcx, %r14      # x
    movq %r8,  %r15      # y
    movq %r9,  %rbp      # tmp

    # zero y
    xorpd %xmm0, %xmm0
    xorl %eax, %eax
.Lzero_y:
    cmpq %r12, %rax
    jae .Lzero_done
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .Lzero_y
.Lzero_done:

    # outer loop
    xorl %eax, %eax      # i = 0
.Louter:
    cmpq %rbx, %rax
    jae .Ldone

    # dot product for tmp[i]
    xorpd %xmm0, %xmm0
    xorl %esi, %esi      # j = 0
    # process 2 doubles at a time (SSE2)
    movq %r12, %rcx
    shrq $1, %rcx        # number of pairs
    testq %rcx, %rcx
    jz .Ldot_scalar

.Ldot_pair:
    movupd (%r13,%rsi,8), %xmm1
    movupd (%r14,%rsi,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $2, %rsi
    decq %rcx
    jnz .Ldot_pair

.Ldot_scalar:
    cmpq %r12, %rsi
    jae .Ldot_done
    movsd (%r13,%rsi,8), %xmm1
    movsd (%r14,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rsi
.Ldot_done:
    movsd %xmm0, (%rbp,%rax,8)

    # broadcast tmp[i] to xmm3
    movsd (%rbp,%rax,8), %xmm3
    movlhps %xmm3, %xmm3   # duplicate

    # update y
    xorl %esi, %esi
    movq %r12, %rcx
    shrq $1, %rcx
    testq %rcx, %rcx
    jz .Lupdate_scalar

.Lupdate_pair:
    movupd (%r13,%rsi,8), %xmm1
    movupd (%r15,%rsi,8), %xmm2
    mulpd %xmm3, %xmm1
    addpd %xmm1, %xmm2
    movupd %xmm2, (%r15,%rsi,8)
    addq $2, %rsi
    decq %rcx
    jnz .Lupdate_pair

.Lupdate_scalar:
    cmpq %r12, %rsi
    jae .Lupdate_done
    movsd (%r13,%rsi,8), %xmm1
    mulsd %xmm3, %xmm1
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r15,%rsi,8)
    incq %rsi
.Lupdate_done:

    # advance A row pointer
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %r13

    incq %rax
    jmp .Louter

.Ldone:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size atax, .-atax
