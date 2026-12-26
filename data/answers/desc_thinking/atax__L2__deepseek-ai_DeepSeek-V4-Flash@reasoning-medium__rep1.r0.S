    .text
    .globl atax
    .type atax, @function
atax:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Copy arguments to callee-saved registers
    mov %rdi, %r10        # m
    mov %rsi, %r11        # n
    mov %rdx, %r12        # A
    mov %rcx, %r13        # x
    mov %r8, %r14         # y
    mov %r9, %r15         # tmp

    # ----- Compute tmp = A * x -----
    # for i = 0; i < m; i++
    xor %ebx, %ebx        # i = 0
.Ltmp_outer:
    cmp %r10, %rbx
    jge .Ltmp_done

    # row_ptr = A + i*n
    mov %rbx, %rax
    imul %r11, %rax
    shl $3, %rax          # *8 (sizeof(double))
    lea (%r12,%rax), %rbp  # row_ptr

    # Zero vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0
    xor %ecx, %ecx        # j = 0

    # If n >= 4, vectorized dot product
    mov %r11, %rax
    sub $4, %rax
    js .Ltmp_scalar

    mov %rax, %rdi        # n-4 (limit)
.Ltmp_vector_loop:
    cmp %rdi, %rcx
    jg .Ltmp_vector_done
    vmovupd (%rbp,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $4, %rcx
    jmp .Ltmp_vector_loop
.Ltmp_vector_done:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltmp_scalar:
    # Process remaining elements (j = rcx .. n-1)
    cmp %r11, %rcx
    jge .Ltmp_store
.Ltmp_scalar_loop:
    vmovsd (%rbp,%rcx,8), %xmm1
    vmovsd (%r13,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rcx
    cmp %r11, %rcx
    jl .Ltmp_scalar_loop

.Ltmp_store:
    # tmp[i] = sum
    vmovsd %xmm0, (%r15,%rbx,8)

    inc %rbx
    jmp .Ltmp_outer
.Ltmp_done:

    # ----- Initialize y to zeros -----
    xor %ecx, %ecx        # j = 0
    mov %r11, %rax
    sub $4, %rax
    js .Linit_scalar
    mov %rax, %rdi        # n-4
.Linit_vector_loop:
    cmp %rdi, %rcx
    jg .Linit_scalar_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rcx,8)
    add $4, %rcx
    jmp .Linit_vector_loop
.Linit_scalar_done:
.Linit_scalar:
    cmp %r11, %rcx
    jge .Linit_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rcx,8)
    inc %rcx
    jmp .Linit_scalar
.Linit_done:

    # ----- Compute y = A^T * tmp -----
    # for i = 0; i < m; i++
    xor %ebx, %ebx        # i = 0
.Ly_outer:
    cmp %r10, %rbx
    jge .Ly_done

    # t = tmp[i]
    vmovsd (%r15,%rbx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # row_ptr = A + i*n
    mov %rbx, %rax
    imul %r11, %rax
    shl $3, %rax
    lea (%r12,%rax), %rbp  # row_ptr

    xor %ecx, %ecx        # j = 0
    mov %r11, %rax
    sub $4, %rax
    js .Ly_scalar

    mov %rax, %rdi        # n-4
.Ly_vector_loop:
    cmp %rdi, %rcx
    jg .Ly_vector_done
    vmovupd (%rbp,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm4, %ymm2
    vmovupd (%r14,%rcx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rcx,8)
    add $4, %rcx
    jmp .Ly_vector_loop
.Ly_vector_done:
.Ly_scalar:
    cmp %r11, %rcx
    jge .Ly_next
.Ly_scalar_loop:
    vmovsd (%rbp,%rcx,8), %xmm1
    vmovsd (%r14,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm4, %xmm1   # A[i][j] * t
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r14,%rcx,8)
    inc %rcx
    cmp %r11, %rcx
    jl .Ly_scalar_loop
.Ly_next:
    inc %rbx
    jmp .Ly_outer
.Ly_done:

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size atax, .-atax
