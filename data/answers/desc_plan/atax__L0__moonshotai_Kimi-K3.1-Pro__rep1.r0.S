    .text
    .globl atax
    .type atax, @function
atax:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12              # m
    movq %rsi, %r13              # n
    movq %rdx, %r14              # current A row
    movq %rcx, %r15              # x
    movq %r8,  %rbx              # y
    movq %r9,  %rbp              # tmp

    movq %rsi, %r10
    andq $-4, %r10               # nvec = n & ~3
    leaq 0(,%rsi,8), %rdx        # row stride = 8*n

    # Initialize all elements of y to zero.
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax              # j = 0

.Linit_vector:
    cmpq %r10, %rax
    jge .Linit_tail
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Linit_vector

.Linit_tail:
    cmpq %r13, %rax
    jge .Linit_done
    vmovsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Linit_tail

.Linit_done:
    xorl %r11d, %r11d            # i = 0

.Lrow_loop:
    cmpq %r12, %r11
    jge .Lrows_done

    # Compute tmp[i] = dot(A[i,*], x).
    vxorpd %ymm1, %ymm1, %ymm1
    xorl %eax, %eax              # j = 0

.Ldot_vector:
    cmpq %r10, %rax
    jge .Ldot_reduce
    vmovupd (%r14,%rax,8), %ymm2
    vmulpd (%r15,%rax,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rax
    jmp .Ldot_vector

.Ldot_reduce:
    # Sum the four vector-lane partial sums into xmm1's low lane.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

.Ldot_tail:
    cmpq %r13, %rax
    jge .Ldot_done
    vmovsd (%r14,%rax,8), %xmm2
    vmulsd (%r15,%rax,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .Ldot_tail

.Ldot_done:
    vmovsd %xmm1, (%rbp,%r11,8)
    vbroadcastsd (%rbp,%r11,8), %ymm1

    # Compute y[j] += A[i,j] * tmp[i].
    xorl %eax, %eax              # j = 0

.Lupdate_vector:
    cmpq %r10, %rax
    jge .Lupdate_tail
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd (%r14,%rax,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Lupdate_vector

.Lupdate_tail:
    cmpq %r13, %rax
    jge .Lrow_done
    vmovsd (%rbx,%rax,8), %xmm2
    vmovsd (%r14,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%rax,8)
    incq %rax
    jmp .Lupdate_tail

.Lrow_done:
    addq %rdx, %r14              # advance to the next A row
    incq %r11
    jmp .Lrow_loop

.Lrows_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
