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
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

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
    vaddsd %xmm5, %xmm0, %xmm0
    incq %rbx
    jmp .Lloop1_remain
.Lloop1_done_inner:
    # Sum the four accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    # Now we have sum in low 64 bits of xmm0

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
    # Check if we have at least 4 elements left
    movq %r10, %rdx
    subq %rbx, %rdx
    cmpq $4, %rdx
    jl .Lloop2_remain
    # Compute index for A[j*n+i] - need to handle stride n
    movq %rbx, %rcx
    imulq %r10, %rcx        # j*n
    addq %rax, %rcx         # j*n + i
    vmovupd (%r15,%rcx,8), %ymm4    # A[j*n+i .. j*n+i+3] - but this is NOT correct for strided access
    # For transposed access, we need to load A[j*n+i], A[(j+1)*n+i], etc.
    # Instead, we'll use scalar loads for this inner loop to keep correctness
    # Actually, let's just use scalar for the whole second loop to avoid complexity
    # Redo this section
    jmp .Lloop2_scalar

.Lloop2_remain:
    cmpq %r10, %rbx
    jge .Lloop2_done_inner
    movq %rbx, %rcx
    imulq %r10, %rcx
    addq %rax, %rcx
    movsd (%r15,%rcx,8), %xmm4
    movsd (%r14,%rbx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    incq %rbx
    jmp .Lloop2_remain

.Lloop2_scalar:
    # Scalar version for second loop
    vxorpd %xmm6, %xmm6, %xmm6    # sum = 0
    xorl %ebx, %ebx
.Lloop2_scalar_inner:
    cmpq %r10, %rbx
    jge .Lloop2_scalar_done
    movq %rbx, %rcx
    imulq %r10, %rcx
    addq %rax, %rcx
    movsd (%r15,%rcx,8), %xmm4
    movsd (%r14,%rbx,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm6
    incq %rbx
    jmp .Lloop2_scalar_inner
.Lloop2_scalar_done:
    movsd %xmm6, %xmm0

.Lloop2_done_inner:
    # Ensure we have the sum in xmm0
    # Sum accumulators if we used vector path (but we forced scalar, so ignore)
    # But since we jumped to scalar, we need to handle the case where we didn't jump
    # Actually, we jumped unconditionally, so just use scalar sum

    # Add to x2[i]
    movsd (%r12,%rax,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r12,%rax,8)

    incq %rax
    cmpq %r10, %rax
    jl .Lloop2_outer

    jmp .Ldone

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
