.globl mvt
.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r10         # n
    movq %rsi, %r11         # x1
    movq %rdx, %r12         # x2
    movq %rcx, %r13         # y_1
    movq %r8, %r14          # y_2
    movq %r9, %r15          # A

    # First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    xorl %eax, %eax         # i = 0
.Lloop1_outer:
    movq %rax, %rcx
    imulq %r10, %rcx        # i*n
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0 (scalar)

    xorl %ebx, %ebx         # j = 0
.Lloop1_inner:
    cmpq %r10, %rbx
    jge .Lloop1_done_inner
    # Check if we have at least 4 elements left
    movq %r10, %rdx
    subq %rbx, %rdx
    cmpq $4, %rdx
    jl .Lloop1_remain
    leaq (%rcx,%rbx), %rdx  # index = i*n + j
    vmovupd (%r15,%rdx,8), %ymm4    # A[i*n+j .. i*n+j+3]
    vmovupd (%r13,%rbx,8), %ymm5    # y_1[j .. j+3]
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0
    addq $4, %rbx
    jmp .Lloop1_inner
.Lloop1_remain:
    # Handle remaining elements (0-3)
    cmpq %r10, %rbx
    jge .Lloop1_done_inner
    leaq (%rcx,%rbx), %rdx
    movsd (%r15,%rdx,8), %xmm4
    movsd (%r13,%rbx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    incq %rbx
    jmp .Lloop1_remain
.Lloop1_done_inner:
    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # sum in low 64 bits

    # Add to x1[i]
    movsd (%r11,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r11,%rax,8)

    incq %rax
    cmpq %r10, %rax
    jl .Lloop1_outer

    # Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
    xorl %eax, %eax         # i = 0
.Lloop2_outer:
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0 (scalar)

    xorl %ebx, %ebx         # j = 0
.Lloop2_inner:
    cmpq %r10, %rbx
    jge .Lloop2_done_inner
    # Vectorize over j, but need to handle stride n
    # Since we access A[j*n+i], consecutive j are spaced n apart
    # We can't vectorize contiguous loads, so use scalar for simplicity
    movq %rbx, %rcx
    imulq %r10, %rcx
    addq %rax, %rcx         # j*n + i
    movsd (%r15,%rcx,8), %xmm4
    movsd (%r14,%rbx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    incq %rbx
    jmp .Lloop2_inner
.Lloop2_done_inner:
    # Add to x2[i]
    movsd (%r12,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r12,%rax,8)

    incq %rax
    cmpq %r10, %rax
    jl .Lloop2_outer

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
