.text
.globl trmm
.type trmm, @function
trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp              # space for alpha

    movsd %xmm0, (%rsp)       # store alpha

    mov %rdi, %r12            # m
    mov %rsi, %r13            # n
    mov %rdx, %r14            # A
    mov %rcx, %r15            # B

    xor %ebx, %ebx            # i = 0
.Lloop_i:
    cmp %r12, %rbx
    jge .Lend_i

    # r8 = &B[i*n]  (base of row i)
    mov %r13, %rax
    imul %rbx, %rax
    lea (%r15,%rax,8), %r8

    xor %ecx, %ecx            # j = 0
.Lloop_j:
    cmp %r13, %rcx
    jge .Lend_j

    # xmm0 = B[i*n + j]
    movsd (%r8,%rcx,8), %xmm0

    # k = i+1
    mov %rbx, %rdx
    inc %rdx
.Lloop_k:
    cmp %r12, %rdx
    jge .Lend_k

    # A[k*m + i]
    mov %r12, %rax
    imul %rdx, %rax
    add %rbx, %rax
    shl $3, %rax              # *8
    movsd (%r14,%rax), %xmm1   # xmm1 = A[k*m + i]

    # B[k*n + j]
    mov %r13, %rax
    imul %rdx, %rax
    add %rcx, %rax
    shl $3, %rax              # *8
    movsd (%r15,%rax), %xmm2   # xmm2 = B[k*n + j]

    mulsd %xmm1, %xmm2        # A * B
    addsd %xmm2, %xmm0        # accumulate

    inc %rdx
    jmp .Lloop_k
.Lend_k:
    # scale by alpha
    mulsd (%rsp), %xmm0
    # store back to B[i*n + j]
    movsd %xmm0, (%r8,%rcx,8)

    inc %rcx
    jmp .Lloop_j
.Lend_j:
    inc %rbx
    jmp .Lloop_i
.Lend_i:

    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size trmm, .-trmm
