.globl jacobi1d
.text

# Constant: 1.0/3.0
.section .rodata
.align 32
one_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333

.text
.align 16
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack to 16 bytes

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rsi, %r14        # r14 = n
    movq %rdx, %r12        # r12 = A base
    movq %rcx, %r13        # r13 = B base
    leaq -1(%r14), %r15    # r15 = n-1 (loop upper bound)

    # Load 1/3 constant into ymm8 for vector ops, xmm8 for scalar
    vmovupd one_third(%rip), %ymm8
    vmovsd one_third(%rip), %xmm9

    # Outer loop counter
    xorl %eax, %eax        # rax = 0 (t counter)

outer_loop:
    cmpq %rdi, %rax
    jge done

    # --- Inner loop 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---
    movl $1, %ebx          # i = 1

    # Check if vector loop is possible: need at least 4 elements (i+3 < n-1)
    leaq -5(%r14), %rcx    # n-5
    cmpq %rcx, %rbx
    jg scalar_tail1        # if 1 > n-5, skip vector loop

vector_loop1:
    # Check if i+3 < n-1 (i.e., i <= n-5)
    cmpq %rcx, %rbx
    jg vector_done1

    # Load A[i-1], A[i], A[i+1] as 4 doubles each
    leaq -1(%rbx), %rdx    # i-1
    vmovupd (%r12,%rdx,8), %ymm0    # ymm0 = A[i-1..i+2]
    vmovupd (%r12,%rbx,8), %ymm1    # ymm1 = A[i..i+3]
    leaq 1(%rbx), %rdx    # i+1
    vmovupd (%r12,%rdx,8), %ymm2    # ymm2 = A[i+1..i+4]

    # Sum and multiply by 1/3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm8, %ymm0, %ymm0

    # Store to B[i]
    vmovupd %ymm0, (%r13,%rbx,8)

    addq $4, %rbx          # i += 4
    jmp vector_loop1

vector_done1:
    jmp scalar_tail1

scalar_tail1:
    cmpq %r15, %rbx        # i < n-1?
    jge inner1_done

    # Scalar: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    leaq -1(%rbx), %rdx
    movsd (%r12,%rdx,8), %xmm0    # A[i-1]
    movsd (%r12,%rbx,8), %xmm1    # A[i]
    addsd %xmm1, %xmm0
    leaq 1(%rbx), %rdx
    movsd (%r12,%rdx,8), %xmm2    # A[i+1]
    addsd %xmm2, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, (%r13,%rbx,8)    # B[i]

    incq %rbx
    jmp scalar_tail1

inner1_done:

    # --- Inner loop 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---
    movl $1, %ebx          # i = 1

    # Same vector check
    leaq -5(%r14), %rcx
    cmpq %rcx, %rbx
    jg scalar_tail2

vector_loop2:
    cmpq %rcx, %rbx
    jg vector_done2

    # Load B[i-1], B[i], B[i+1] as 4 doubles each
    leaq -1(%rbx), %rdx
    vmovupd (%r13,%rdx,8), %ymm0    # B[i-1..i+2]
    vmovupd (%r13,%rbx,8), %ymm1    # B[i..i+3]
    leaq 1(%rbx), %rdx
    vmovupd (%r13,%rdx,8), %ymm2    # B[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm8, %ymm0, %ymm0

    vmovupd %ymm0, (%r12,%rbx,8)    # A[i]

    addq $4, %rbx
    jmp vector_loop2

vector_done2:

scalar_tail2:
    cmpq %r15, %rbx
    jge inner2_done

    leaq -1(%rbx), %rdx
    movsd (%r13,%rdx,8), %xmm0    # B[i-1]
    movsd (%r13,%rbx,8), %xmm1    # B[i]
    addsd %xmm1, %xmm0
    leaq 1(%rbx), %rdx
    movsd (%r13,%rdx,8), %xmm2    # B[i+1]
    addsd %xmm2, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, (%r12,%rbx,8)    # A[i]

    incq %rbx
    jmp scalar_tail2

inner2_done:

    incq %rax                # t++
    jmp outer_loop

done:
    addq $8, %rsp            # deallocate stack align
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
