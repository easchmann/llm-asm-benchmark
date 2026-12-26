.text
.globl mm2
.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r10
    push %r11
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp

    # Save alpha and beta
    movsd %xmm0, -64(%rbp)
    movsd %xmm1, -72(%rbp)

    # Save pointers to callee-saved registers
    mov %r9, %rbx             # rbx = p_A
    mov %r8, %r13             # r13 = p_tmp
    mov [rbp+16], %r10        # r10 = p_B
    mov [rbp+24], %r11        # r11 = p_C
    mov [rbp+32], %r12        # r12 = p_D

    # Save sizes
    mov %rdi, %r14            # r14 = ni
    mov %rsi, %r15            # r15 = nj
    mov %rdx, %r8             # r8  = nk
    mov %rcx, %r9             # r9  = nl

    # Precompute strides (element size = 8 bytes)
    mov %r15, %rax
    sal $3, %rax
    mov %rax, -80(%rbp)       # stride_nj = nj * 8

    mov %r9, %rax
    sal $3, %rax
    mov %rax, -88(%rbp)       # stride_nl = nl * 8

    # ================================================================
    # Step 1: tmp = A * B
    #   tmp[i][j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # ================================================================
    mov $0, %rdi
.Ls1_i:
    cmp %r14, %rdi
    jge .Ls1_done

    mov $0, %rsi
.Ls1_j:
    cmp %r15, %rsi
    jge .Ls1_i_done

    # A pointer: &A[i*nk + 0], steps by +8
    mov %r8, %rax
    imul %rdi, %rax
    sal $3, %rax
    lea (%rbx, %rax), %rax

    # B pointer: &B[0*nj + j] = &B[j], steps by +nj*8
    mov %rsi, %rcx
    sal $3, %rcx
    lea (%r10, %rcx), %rcx

    # Inner k-loop
    xorpd %xmm0, %xmm0
    mov %r8, %rdx
.Ls1_k:
    movsd (%rax), %xmm1
    mulsd (%rcx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rax
    add -80(%rbp), %rcx
    dec %rdx
    jnz .Ls1_k

    # Store: tmp[i*nj + j] = sum
    mov %r15, %rax
    imul %rdi, %rax
    add %rsi, %rax
    sal $3, %rax
    movsd %xmm0, (%r13, %rax)

    inc %rsi
    jmp .Ls1_j
.Ls1_i_done:
    inc %rdi
    jmp .Ls1_i
.Ls1_done:

    # ================================================================
    # Step 2: D = alpha * (tmp * C) + beta * D
    #   D[i][j] = alpha * (sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j])
    #           + beta * D[i*nl+j]
    # ================================================================
    mov $0, %rdi
.Ls2_i:
    cmp %r14, %rdi
    jge .Ls2_done

    mov $0, %rsi
.Ls2_j:
    cmp %r9, %rsi
    jge .Ls2_i_done

    # tmp pointer: &tmp[i*nj + 0], steps by +8
    mov %r15, %rax
    imul %rdi, %rax
    sal $3, %rax
    lea (%r13, %rax), %rax

    # C pointer: &C[0*nl + j] = &C[j], steps by +nl*8
    mov %rsi, %rcx
    sal $3, %rcx
    lea (%r11, %rcx), %rcx

    # Inner k-loop (k from 0 to nj-1)
    xorpd %xmm0, %xmm0
    mov %r15, %rdx
.Ls2_k:
    movsd (%rax), %xmm1
    mulsd (%rcx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rax
    add -88(%rbp), %rcx
    dec %rdx
    jnz .Ls2_k

    # D[i*nl+j] = alpha * sum + beta * D[i*nl+j]
    mov %r9, %rax
    imul %rdi, %rax
    add %rsi, %rax
    sal $3, %rax

    movsd -64(%rbp), %xmm1       # xmm1 = alpha
    mulsd %xmm0, %xmm1           # xmm1 = alpha * sum
    movsd (%r12, %rax), %xmm2   # xmm2 = D[i*nl+j]
    mulsd -72(%rbp), %xmm2       # xmm2 = D[i*nl+j] * beta
    addsd %xmm1, %xmm2           # xmm2 = alpha*sum + beta*D[i*nl+j]
    movsd %xmm2, (%r12, %rax)   # store back

    inc %rsi
    jmp .Ls2_j
.Ls2_i_done:
    inc %rdi
    jmp .Ls2_i
.Ls2_done:

    # Epilogue
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %r11
    pop %r10
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
