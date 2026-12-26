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

    # Save callee-saved registers we will use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11

    # Set up registers
    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r12        # r12 = x1
    mov %rdx, %r13        # r13 = x2
    mov %rcx, %r14        # r14 = y_1
    mov %r8,  %r15        # r15 = y_2
    # %r9 = A

    # If n == 0, return
    test %rbx, %rbx
    jz .mvt_done

    # Precompute n * 8 for column stepping
    mov %rbx, %r10
    shl $3, %r10          # r10 = n * 8 (step between rows in bytes)

    # Outer loop: i = 0 to n-1
    xor %rax, %rax        # rax = i

.mvt_outer:
    cmp %rbx, %rax
    je .mvt_end

    # ---- Compute x1[i] += A[i,*] . y_1 ----
    # Row i starts at A + i*n
    mov %rax, %r11
    imul %rbx, %r11       # r11 = i * n
    lea (%r9, %r11, 8), %rcx   # rcx = &A[i*n] (pointer to start of row i)

    # Inner loop for dot product: sum = 0
    vxorpd %xmm0, %xmm0, %xmm0

    mov %rbx, %r11        # r11 = loop counter (n iterations)
    mov %r14, %rdx        # rdx = pointer to y_1

.mvt_dot1:
    test %r11, %r11
    jz .mvt_dot1_end
    vmulpd (%rcx), %xmm0, %xmm0
    vaddpd (%rdx), %xmm0, %xmm0
    addq $16, %rcx
    addq $16, %rdx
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
    shl $3, %r11          # r11 = i * 8
    add %r9, %r11         # r11 = &A[i] (pointer to first element of column i)

    # Inner loop for dot product: sum = 0
    vxorpd %xmm0, %xmm0, %xmm0

    mov %rbx, %rcx        # rcx = loop counter (n iterations)
    mov %r15, %rdx        # rdx = pointer to y_2

.mvt_dot2:
    test %rcx, %rcx
    jz .mvt_dot2_end
    vmulpd (%r11), %xmm0, %xmm0
    vaddpd (%rdx), %xmm0, %xmm0
    addq %r10, %r11       # r10 = n*8, step to next row
    addq $16, %rdx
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
