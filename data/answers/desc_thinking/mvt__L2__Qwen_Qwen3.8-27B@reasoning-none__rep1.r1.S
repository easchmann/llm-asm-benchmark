    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V ABI x86-64:
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A

    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    push %r12
    push %r13

    # Set up
    mov %rdi, %rbx       # n
    mov %rsi, %r12      # x1
    mov %rdx, %r13      # x2
    mov %rcx, %r14      # y_1
    mov %r8,  %r15      # y_2
    # %r9 = A

    # If n == 0, return
    test %rbx, %rbx
    jz .mvt_done

    # Precompute n * 8 for column stepping
    mov %rbx, %r10
    shl $3, %r10         # r10 = n * 8

    # Outer loop: i = 0 to n-1
    xor %rax, %rax       # i = 0

.mvt_outer:
    cmp %rbx, %rax
    je .mvt_end

    # ---- Compute x1[i] += A[i,*] . y_1 ----
    # Row i starts at A + i*n
    mov %rax, %r11
    imul %rbx, %r11      # r11 = i * n
    lea (%r9, %r11, 8), %rcx   # rcx = &A[i*n]

    # Accumulator
    vxorpd %xmm0, %xmm0, %xmm0

    mov %rbx, %r11       # inner loop count
    mov %r14, %rdx       # d x = y_1 pointer

.mvt_dot1:
    test %r11, %r11
    jz .mvt_dot1_end
    vmulsd (%rcx), %xmm0, %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    addq $8, %rcx
    addq $8, %rdx
    decq %r11
    jmp .mvt_dot1

.mvt_dot1_end:
    # x1[i] += sum
    vmovsd (%r12, %rax, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12, %rax, 8)

    # ---- Compute x2[i] += A[*,i] . y_2 ----
    # A[j*n + i] for j = 0..n-1
    # Start at A[i] (which is A[0*n + i])
    mov %rax, %r11
    shl $3, %r11         # r11 = i * 8
    add %r9, %r11        # r11 = &A[i]

    vxorpd %xmm0, %xmm0, %xmm0

    mov %rbx, %r10       # wait, %r10 = n*8. Let me use a different register.
    # Actually, I need to save n*8. Let me use %r10 for n*8 and use a different register for the step.
    # Let me reconsider: I'll use %r10 for n*8 (precomputed), and for the inner loop I'll use %r11 as pointer and %r12 is x1...
    # This is getting messy. Let me use a simpler approach.

    # Let me restart the column dot product with cleaner registers.
    # I'll use:
    #   %r11 = pointer to A[i] (start of column i)
    #   %rdx = pointer to y_2
    #   %r10 = n*8 (step)
    #   %r12 is x1, so I can't use it
    #   I'll use %r13 for x2, so I can't use it either
    #   Let me use %rcx for the loop counter

    mov %rbx, %rcx       # rcx = n (loop count)
    mov %r15, %rdx       # d x = y_2 pointer

.mvt_dot2:
    test %rcx, %rcx
    jz .mvt_dot2_end
    vmulsd (%r11), %xmm0, %xmm0
    vaddsd (%rdx), %xmm0, %xmm0
    addq %r10, %r11      # r10 = n*8
    addq $8, %rdx
    decq %rcx
    jmp .mvt_dot2

.mvt_dot2_end:
    # x2[i] += sum
    vmovsd (%r13, %rax, 8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r13, %rax, 8)

    # Next i
    incq %rax
    jmp .mvt_outer

.mvt_end:
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.mvt_done:
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mvt, .-mvt
