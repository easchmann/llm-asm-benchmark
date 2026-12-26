        .text
        .globl  syrk
        .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# Arguments:
#   rdi  = n
#   rsi  = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx  = C
#   rcx  = A
#
# Register usage after initialization:
#   rbx  = address of A row i
#   r12  = A row stride in bytes (m * 8)
#   r13  = C row stride in bytes (n * 8)
#   r14  = address of C row i
#   r15  = number of lower-triangle elements in row i (i + 1)
#   r8   = address of A row j
#   r9   = address of C[i,j]
#   r10  = number of j values remaining in this row
#   r11  = number of k values remaining in the current dot product
#   rax  = k index

syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r12
        shlq    $3, %r12              # A row stride = m * sizeof(double)
        movq    %rdi, %r13
        shlq    $3, %r13              # C row stride = n * sizeof(double)

        movq    %rcx, %rbx            # A row 0
        movq    %rdx, %r14            # C row 0
        movl    $1, %r15d             # Row 0 has one lower-triangle element

.Lrow_loop:
        movq    %rcx, %r8             # Start with A row 0 (j = 0)
        movq    %r14, %r9             # Start at C[i,0]
        movq    %r15, %r10

.Lcolumn_loop:
        # Compute dot(A[i,*], A[j,*]) four doubles at a time.
        vxorpd  %ymm2, %ymm2, %ymm2   # Four partial sums
        xorl    %eax, %eax            # k = 0
        movq    %rsi, %r11            # k values remaining

.Ldot_vector_loop:
        cmpq    $4, %r11
        jb      .Ldot_reduce

        vmovupd (%rbx,%rax,8), %ymm3
        vmulpd  (%r8,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2

        addq    $4, %rax
        subq    $4, %r11
        jmp     .Ldot_vector_loop

.Ldot_reduce:
        # Reduce the four 64-bit partial sums to one scalar in xmm2.
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        # Handle the remaining zero to three products.
        testq   %r11, %r11
        jz      .Ldot_finished

.Ldot_scalar_loop:
        vmovsd  (%rbx,%rax,8), %xmm3
        vmulsd  (%r8,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        incq    %rax
        decq    %r11
        jnz     .Ldot_scalar_loop

.Ldot_finished:
        # C[i,j] = alpha * dot_product + beta * C[i,j]
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r9), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        addq    $8, %r9               # Next C column
        addq    %r12, %r8             # Next A row (j + 1)
        decq    %r10
        jnz     .Lcolumn_loop

        addq    %r12, %rbx            # Next A row (i + 1)
        addq    %r13, %r14            # Next C row
        incq    %r15                  # One more element in the next row
        decq    %rdi
        jnz     .Lrow_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
