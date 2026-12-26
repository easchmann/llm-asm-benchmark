    .text
    .globl syrk
    .type syrk, @function

    # System V ABI (x86-64):
    #   %rdi = n (long)
    #   %rsi = m (long)
    #   %xmm0 = alpha (double)
    #   %xmm1 = beta (double)
    #   %rdx = C (double*)
    #   %rcx = A (const double*)
    #
    # Wait - the calling convention order for 6 args:
    #   arg1: %rdi = n
    #   arg2: %rsi = m
    #   arg3: %xmm0 = alpha (first double goes to xmm0)
    #   arg4: %xmm1 = beta (second double goes to xmm1)
    #   arg5: %rdx = C
    #   arg6: %rcx = A

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r12        # r12 = m
    mov %rdx, %r13        # r13 = C
    mov %rcx, %r14        # r14 = A
    movsd %xmm0, %xmm3    # xmm3 = alpha
    movsd %xmm1, %xmm4    # xmm4 = beta

    # If n is 0, return immediately
    cmp $0, %rbx
    je .Ldone

    xor %r15, %r15        # i = 0

.Louter:
    xor %r11, %r11        # j = 0

.Lmid:
    cmp %r15, %r11
    jg .Lmid_done

    # Compute pointers to A[i] and A[j]
    mov %r15, %rax
    imul %r12, %rax
    lea (%r14,%rax,8), %rax      # rax = &A[i][0]

    mov %r11, %rdx
    imul %r12, %rdx
    lea (%r14,%rdx,8), %rdx      # rdx = &A[j][0]

    # Compute dot product of A[i] and A[j] over m elements
    xorpd %xmm0, %xmm0
    xor %r10, %r10              # k = 0

.Linner:
    cmp %r12, %r10
    jge .Linner_done

    # Load two doubles from A[i] and A[j]
    movapd (%rax,%r10,8), %xmm1
    movapd (%rdx,%r10,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0

    add $2, %r10
    jmp .Linner

.Linner_done:
    # Handle odd m
    test $1, %r12
    jz .Linner_even

    mov %r12, %r10
    dec %r10                    # k = m-1
    movsd (%rax,%r10,8), %xmm1
    movsd (%rdx,%r10,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

.Linner_even:
    # Sum the two halves of xmm0
    shufpd $1, %xmm0, %xmm1
    addpd %xmm0, %xmm1         # xmm1 = scalar dot product

    # C[i*n + j] = beta * C[i*n + j] + alpha * dot
    mov %r15, %rax
    imul %rbx, %rax
    add %r11, %rax
    lea (%r13,%rax,8), %rax    # rax = &C[i][j]

    movsd (%rax), %xmm2
    mulsd %xmm4, %xmm2         # xmm2 = beta * C[i][j]
    mulsd %xmm3, %xmm1         # xmm1 = alpha * dot
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rax)

    inc %r11
    jmp .Lmid

.Lmid_done:
    inc %r15
    cmp %rbx, %r15
    jl .Louter

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size syrk, .-syrk
