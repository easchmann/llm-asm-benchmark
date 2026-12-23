.text
.globl atax
.type atax, @function
atax:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    mov %rdi, %r12      # m
    mov %rsi, %r13      # n
    mov %rdx, %r14      # A
    mov %rcx, %r15      # x
    mov %r8,  %rbx      # y
    mov %r9,  %rbp      # tmp

    # ---- Zero y[0..n-1] ----
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.zero_loop:
    cmp %r13, %rax
    jge .zero_done
    movsd %xmm0, (%rbx,%rax,8)
    inc %rax
    jmp .zero_loop
.zero_done:

    # ---- Outer loop over i ----
    xor %r10, %r10          # i = 0
.outer:
    cmp %r12, %r10
    jge .end_outer

    # row base pointer = A + i*n*8
    mov %r10, %rsi
    imul %r13, %rsi          # rsi = i*n
    lea (%r14,%rsi,8), %rcx  # rcx = &A[i*n]

    xorpd %xmm1, %xmm1       # dot accumulator
    xor %r11, %r11           # j = 0
.inner1:
    cmp %r13, %r11
    jge .inner1_done
    movsd (%rcx,%r11,8), %xmm0      # A[i*n+j]
    mulsd (%r15,%r11,8), %xmm0      # * x[j]
    addsd %xmm0, %xmm1
    inc %r11
    jmp .inner1
.inner1_done:
    movsd %xmm1, (%rbp,%r10,8)      # tmp[i] = dot

    xor %r11, %r11
.inner2:
    cmp %r13, %r11
    jge .inner2_done
    movsd (%rcx,%r11,8), %xmm0      # A[i*n+j]
    mulsd %xmm1, %xmm0               # * tmp[i]
    movsd (%rbx,%r11,8), %xmm2      # y[j]
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rbx,%r11,8)
    inc %r11
    jmp .inner2
.inner2_done:

    inc %r10
    jmp .outer
.end_outer:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size atax, .-atax
