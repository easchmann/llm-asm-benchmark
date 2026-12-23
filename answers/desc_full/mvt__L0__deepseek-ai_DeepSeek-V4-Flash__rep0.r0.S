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

    # Check if n is small (n < 4) – handle scalar
    cmpq $4, %r10
    jl .Lloop_scalar

    # First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    xorl %eax, %eax         # i = 0
.Lloop1_outer:
    movq %rax, %rcx
    imulq %r10, %rcx        # i*n
    vxorpd %ymm0, %ymm0, %ymm0  # accumulate 4 doubles
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorl %ebx, %ebx         # j = 0
    # Process 4 elements at a time
.Lloop1_inner:
    cmpq %r10, %rbx
    jge .Lloop1_done_inner
    leaq (%rcx,%rbx), %rdx  # index = i*n + j
    vmovupd (%r15,%rdx,8), %ymm4    # A[i*n+j .. i*n+j+3]
    vmovupd (%r13,%rbx,8), %ymm5    # y_1[j .. j+3]
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0
    addq $4, %rbx
    cmpq %r10, %rbx
    jle .Lloop1_inner
    # Handle remainder if any
.Lloop1_done_inner:
    # Sum the four accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovq %xmm0, %xmm0      # low 64 bits are sum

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
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorl %ebx, %ebx         # j = 0
.Lloop2_inner:
    cmpq %r10, %rbx
    jge .Lloop2_done_inner
    movq %rbx, %rcx
    imulq %r10, %rcx        # j*n
    addq %rax, %rcx         # j*n + i
    vmovupd (%r15,%rcx,8), %ymm4    # A[j*n+i .. j*n+i+3]
    vmovupd (%r14,%rbx,8), %ymm5    # y_2[j .. j+3]
    vmulpd %ymm4, %ymm5, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0
    addq $4, %rbx
    cmpq %r10, %rbx
    jle .Lloop2_inner
.Lloop2_done_inner:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovq %xmm0, %xmm0

    movsd (%r12,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r12,%rax,8)

    incq %rax
    cmpq %r10, %rax
    jl .Lloop2_outer

    jmp .Ldone

.Lloop_scalar:
    # Scalar fallback for n < 4
    xorl %eax, %eax
.Lscalar_outer1:
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ebx, %ebx
.Lscalar_inner1:
    movq %rax, %rcx
    imulq %r10, %rcx
    addq %rbx, %rcx
    movsd (%r15,%rcx,8), %xmm1
    movsd (%r13,%rbx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rbx
    cmpq %r10, %rbx
    jl .Lscalar_inner1
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r11,%rax,8)
    incq %rax
    cmpq %r10, %rax
    jl .Lscalar_outer1

    xorl %eax, %eax
.Lscalar_outer2:
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ebx, %ebx
.Lscalar_inner2:
    movq %rbx, %rcx
    imulq %r10, %rcx
    addq %rax, %rcx
    movsd (%r15,%rcx,8), %xmm1
    movsd (%r14,%rbx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rbx
    cmpq %r10, %rbx
    jl .Lscalar_inner2
    movsd (%r12,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r12,%rax,8)
    incq %rax
    cmpq %r10, %rax
    jl .Lscalar_outer2

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
