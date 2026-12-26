.globl gemver
gemver:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # Allocate space for alpha and beta
    sub $16, %rsp
    movsd %xmm0, (%rsp)    # alpha
    movsd %xmm1, 8(%rsp)   # beta

    # Move integer arguments to callee-saved registers
    mov %rdi, %r12         # n
    mov %rdx, %r13         # A
    mov %rcx, %r14         # u1
    mov %r8, %r15          # v1
    mov %r9, %rbx          # u2

    # Load stack arguments
    mov 72(%rsp), %rbp     # v2
    mov 80(%rsp), %r9      # w
    mov 88(%rsp), %r8      # x
    mov 96(%rsp), %r10     # y
    mov 104(%rsp), %r11    # z

    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    xor %eax, %eax         # i = 0
step1_outer:
    cmp %r12, %rax
    jge step1_outer_done
    movsd (%r14,%rax,8), %xmm0   # u1[i]
    movsd (%rbx,%rax,8), %xmm1   # u2[i]
    # row offset = i*n
    mov %rax, %rcx
    imul %r12, %rcx
    xor %edx, %edx         # j = 0
step1_inner:
    cmp %r12, %rdx
    jge step1_inner_done
    # sum = u1[i]*v1[j] + u2[i]*v2[j]
    movsd (%r15,%rdx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd (%rbp,%rdx,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    # A[base+j] += sum
    lea (%r13,%rcx,8), %rsi
    movsd (%rsi,%rdx,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rsi,%rdx,8)
    inc %rdx
    jmp step1_inner
step1_inner_done:
    inc %rax
    jmp step1_outer
step1_outer_done:

    # Step 2: x = x + z
    xor %eax, %eax
step2_addz:
    cmp %r12, %rax
    jge step2_addz_done
    movsd (%r8,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rax,8)
    inc %rax
    jmp step2_addz
step2_addz_done:

    # Step 2 continued: x = x + beta * A^T * y
    movsd 8(%rsp), %xmm6   # beta
    xor %eax, %eax         # j = 0
step2_outer:
    cmp %r12, %rax
    jge step2_outer_done
    # beta * y[j]
    movsd (%r10,%rax,8), %xmm7
    mulsd %xmm6, %xmm7
    # row offset = j*n
    mov %rax, %rcx
    imul %r12, %rcx
    xor %edx, %edx         # i = 0
step2_inner:
    cmp %r12, %rdx
    jge step2_inner_done
    lea (%r13,%rcx,8), %rsi
    movsd (%rsi,%rdx,8), %xmm0   # A[j*n+i]
    mulsd %xmm7, %xmm0
    movsd (%r8,%rdx,8), %xmm1    # x[i]
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%rdx,8)
    inc %rdx
    jmp step2_inner
step2_inner_done:
    inc %rax
    jmp step2_outer
step2_outer_done:

    # Step 3: w = w + alpha * A * x
    movsd (%rsp), %xmm6   # alpha
    xor %eax, %eax         # i = 0
step3_outer:
    cmp %r12, %rax
    jge step3_outer_done
    # row offset = i*n
    mov %rax, %rcx
    imul %r12, %rcx
    xorpd %xmm7, %xmm7     # sum = 0
    xor %edx, %edx         # j = 0
step3_inner:
    cmp %r12, %rdx
    jge step3_inner_done
    lea (%r13,%rcx,8), %rsi
    movsd (%rsi,%rdx,8), %xmm0   # A[i*n+j]
    movsd (%r8,%rdx,8), %xmm1    # x[j]
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm7
    inc %rdx
    jmp step3_inner
step3_inner_done:
    # w[i] += alpha * sum
    mulsd %xmm6, %xmm7
    movsd (%r9,%rax,8), %xmm0    # w[i]
    addsd %xmm7, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp step3_outer
step3_outer_done:

    # Restore stack and registers
    add $16, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
