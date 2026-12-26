.text
.globl mm2
.type mm2, @function

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp

    # Args: %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl
    #       %xmm0=alpha, %xmm1=beta
    #       %r8=tmp, %r9=A, %r10=B, %r11=C
    #       D is 9th int param → on stack at 16(%rbp)

    # Load D from stack into callee-saved register
    mov 16(%rbp), %r12          # r12 = D

    # Save pointers to callee-saved registers
    mov %r9, %rbx               # rbx = A
    mov %r8, %r13               # r13 = tmp
    mov %r10, %r14              # r14 = B
    mov %r11, %r15              # r15 = C

    # Save sizes to stack
    mov %rdi, -48(%rbp)         # ni
    mov %rsi, -56(%rbp)         # nj
    mov %rdx, -64(%rbp)         # nk
    mov %rcx, -72(%rbp)         # nl

    # Save alpha, beta
    movsd %xmm0, -80(%rbp)      # alpha
    movsd %xmm1, -88(%rbp)      # beta

    # Precompute strides in bytes
    mov -56(%rbp), %rax
    sal $3, %rax
    mov %rax, -96(%rbp)         # stride_nj = nj * 8

    mov -72(%rbp), %rax
    sal $3, %rax
    mov %rax, -104(%rbp)        # stride_nl = nl * 8

    # ============================================================
    # Step 1: tmp = A * B
    #   tmp[i][j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # ============================================================
    mov $0, %rdi
.Ls1_i:
    mov -48(%rbp), %rax
    cmp %rax, %rdi
    jge .Ls1_done

    mov $0, %rsi
.Ls1_j:
    mov -56(%rbp), %rax
    cmp %rax, %rsi
    jge .Ls1_i_done

    # A row start: A + i * nk * 8
    mov -64(%rbp), %rax
    imul %rdi, %rax
    sal $3, %rax
    lea (%rbx, %rax), %rcx      # rcx = &A[i][0]

    # B column start: B + j * 8
    mov %rsi, %rax
    sal $3, %rax
    lea (%r14, %rax), %rdx      # rdx = &B[0][j]

    # k-loop
    xorpd %xmm0, %xmm0
    mov -64(%rbp), %r8
.Ls1_k:
    movsd (%rcx), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rcx
    add -96(%rbp), %rdx         # stride by nj*8
    dec %r8
    jnz .Ls1_k

    # Store tmp[i*nj + j]
    mov -56(%rbp), %rax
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

    # ============================================================
    # Step 2: D = alpha * (tmp * C) + beta * D
    #   D[i][j] = alpha * sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]
    #             + beta * D[i*nl+j]
    # ============================================================
    mov $0, %rdi
.Ls2_i:
    mov -48(%rbp), %rax
    cmp %rax, %rdi
    jge .Ls2_done

    mov $0, %rsi
.Ls2_j:
    mov -72(%rbp), %rax
    cmp %rax, %rsi
    jge .Ls2_i_done

    # tmp row start: tmp + i * nj * 8
    mov -56(%rbp), %rax
    imul %rdi, %rax
    sal $3, %rax
    lea (%r13, %rax), %rcx      # rcx = &tmp[i][0]

    # C column start: C + j * 8
    mov %rsi, %rax
    sal $3, %rax
    lea (%r15, %rax), %rdx      # rdx = &C[0][j]

    # k-loop (k from 0 to nj-1)
    xorpd %xmm0, %xmm0
    mov -56(%rbp), %r8
.Ls2_k:
    movsd (%rcx), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    add $8, %rcx
    add -104(%rbp), %rdx        # stride by nl*8
    dec %r8
    jnz .Ls2_k

    # D[i*nl + j] = alpha * sum + beta * D[i*nl + j]
    mov -72(%rbp), %rax
    imul %rdi, %rax
    add %rsi, %rax
    sal $3, %rax

    movsd -80(%rbp), %xmm1      # alpha
    mulsd %xmm0, %xmm1          # alpha * sum
    movsd (%r12, %rax), %xmm2   # D[i][j]
    mulsd -88(%rbp), %xmm2      # D[i][j] * beta
    addsd %xmm1, %xmm2          # alpha*sum + beta*D
    movsd %xmm2, (%r12, %rax)   # store

    inc %rsi
    jmp .Ls2_j
.Ls2_i_done:
    inc %rdi
    jmp .Ls2_i
.Ls2_done:

    # Epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm2, .-mm2
