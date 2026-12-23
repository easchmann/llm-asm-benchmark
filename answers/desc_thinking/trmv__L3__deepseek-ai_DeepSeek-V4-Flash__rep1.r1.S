    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r12         # n
    movq %rsi, %r13         # L
    movq %rdx, %r14         # x
    movq %rcx, %r15         # y

    # Zero the output array
    movq %r15, %rdi
    xorl %eax, %eax
    movq %r12, %rcx
    rep stosq                # zero y[0..n-1]

    # For each i from 0 to n-1:
    #   y[i] = sum_{j=0..i} L[i*n+j] * x[j]

    xorl %ebx, %ebx          # row index i = 0
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # Compute pointer to L[i*n + 0]
    movq %rbx, %rax
    imulq %r12, %rax        # rax = i*n
    leaq (%r13,%rax,8), %r8 # r8 = L + i*n*8 (double)

    # Scalar computation for this row
    xorl %ecx, %ecx          # j = 0
    vxorpd %xmm0, %xmm0, %xmm0  # accumulator

.Linn_loop:
    cmpq %rbx, %rcx          # while j <= i
    jg .Lstore

    movsd (%r8,%rcx,8), %xmm1    # L[i*n+j]
    movsd (%r14,%rcx,8), %xmm2    # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0             # accumulate in low double

    incq %rcx
    jmp .Linn_loop

.Lstore:
    movsd %xmm0, (%r15,%rbx,8)    # store result

    incq %rbx                      # next row
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size trmv, .-trmv
