.globl trmm
.text

trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A (m x m)
    # rcx = B (m x n)

    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    cmpq $1, %rdi
    jl .Ldone

    # Broadcast alpha to xmm15
    vbroadcastsd %xmm0, %xmm15

    # Outer loop: i = m-1 downto 0
    leaq -1(%rdi), %r9

.Lloop_i:
    # r8 = &B[i][0]
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r8

    # Step 1: scale row i by alpha
    movq %rsi, %r10
    movq %r8, %rax

.Lscale4:
    cmpq $4, %r10
    jb .Lscale1
    vmovupd (%rax), %xmm1
    vmulpd %xmm15, %xmm1, %xmm1
    vmovupd %xmm1, (%rax)
    addq $32, %rax
    subq $4, %r10
    jmp .Lscale4

.Lscale1:
    test %r10, %r10
    jz .Lscale_done
    vmovsd (%rax), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)
    addq $8, %rax
    dec %r10
    jnz .Lscale1

.Lscale_done:

    # Step 2: for k = i+1 .. m-1: B[i] += A[k][i] * B[k]
    leaq 1(%r9), %r11

.Lloop_k:
    cmpq %rdi, %r11
    jge .Lnext_i

    # Load A[k][i] = A[k*m + i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r9, %rax
    vmovsd (%rdx,%rax,8), %xmm1
    vbroadcastsd %xmm1, %xmm1

    # r10 = &B[k][0]
    movq %r11, %rax
    imulq %rsi, %rax
    leaq (%rcx,%rax,8), %r10

    movq %r8, %rax
    movq %rsi, %r12

.Ladd4:
    cmpq $4, %r12
    jb .Ladd1
    vmovupd (%r10), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd (%rax), %xmm2, %xmm2
    vmovupd %xmm2, (%rax)
    addq $32, %r10
    addq $32, %rax
    subq $4, %r12
    jmp .Ladd4

.Ladd1:
    test %r12, %r12
    jz .Ladd_done
    vmovsd (%r10), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%rax), %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    addq $8, %r10
    addq $8, %rax
    dec %r12
    jnz .Ladd1

.Ladd_done:
    inc %r11
    jmp .Lloop_k

.Lnext_i:
    dec %r9
    test %r9, %r9
    jns .Lloop_i

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
