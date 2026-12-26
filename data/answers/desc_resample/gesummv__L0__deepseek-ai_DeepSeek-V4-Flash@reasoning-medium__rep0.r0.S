.text
.globl gesummv
gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to safe registers
    movq %rdi, %r12        # n
    movq %rsi, %r13        # A
    movq %rdx, %r14        # B
    movq %rcx, %rbx        # tmp
    movq %r8, %r15         # x
    movq %r9, %rbp         # y
    # Save alpha, beta
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9

    # Initialize pointers for outer loop
    movq %r13, %rsi        # A_row = A
    movq %r14, %rdx        # B_row = B
    movq %rbx, %rcx        # tmp_ptr = tmp
    movq %rbp, %r9         # y_ptr = y
    xorl %r11d, %r11d      # i = 0

.Louter_loop:
    cmp %r12, %r11
    jge .Ldone

    # Initialize scalar accumulators
    vxorpd %xmm10, %xmm10, %xmm10
    vxorpd %xmm11, %xmm11, %xmm11

    # Vector loop setup
    movq %r12, %rdi        # rdi = n
    movq %rdi, %rax
    andq $3, %rax          # rax = n % 4
    subq %rax, %rdi        # rdi = vector_limit
    xorl %r8d, %r8d        # j = 0
    test %rdi, %rdi
    jle .Ltail_start        # skip vector loop if n < 4

    # Initialize vector accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

.Lvector_loop:
    vmovupd (%rsi,%r8,8), %ymm2
    vmovupd (%rdx,%r8,8), %ymm3
    vmovupd (%r15,%r8,8), %ymm4
    vmulpd %ymm4, %ymm2, %ymm5
    vmulpd %ymm4, %ymm3, %ymm6
    vaddpd %ymm5, %ymm0, %ymm0
    vaddpd %ymm6, %ymm1, %ymm1
    addq $4, %r8
    cmpq %rdi, %r8
    jl .Lvector_loop

    # Horizontal sum for tmp (ymm0) -> add to xmm10
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vmovapd %xmm0, %xmm3
    vunpckhpd %xmm0, %xmm0, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    addsd %xmm0, %xmm10

    # Horizontal sum for y (ymm1) -> add to xmm11
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vmovapd %xmm1, %xmm3
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    addsd %xmm1, %xmm11

.Ltail_start:
    # rax still contains n % 4 (tail count)
    test %rax, %rax
    jle .Ltail_done
    # Tail loop
    xorl %r10d, %r10d      # tail counter k = 0
.Ltail_loop:
    cmp %rax, %r10
    jge .Ltail_done
    # j = r8 + r10
    movq %r8, %rdi
    addq %r10, %rdi        # j = r8 + r10
    # tmp[i] += A[i*n+j] * x[j]
    movsd (%rsi,%rdi,8), %xmm2
    mulsd (%r15,%rdi,8), %xmm2
    addsd %xmm2, %xmm10
    # y[i] += B[i*n+j] * x[j]
    movsd (%rdx,%rdi,8), %xmm3
    mulsd (%r15,%rdi,8), %xmm3
    addsd %xmm3, %xmm11
    incq %r10
    jmp .Ltail_loop
.Ltail_done:

    # Store tmp[i] (accumulated sum)
    movsd %xmm10, (%rcx)
    # Compute final y[i] = alpha * tmp[i] + beta * y[i]
    mulsd %xmm8, %xmm10    # xmm10 = alpha * tmp
    mulsd %xmm9, %xmm11    # xmm11 = beta * y
    addsd %xmm11, %xmm10
    movsd %xmm10, (%r9)

    # Increment pointers for next row
    movq %r12, %rax
    shlq $3, %rax          # rax = n * 8
    addq %rax, %rsi        # A_row += n*8
    addq %rax, %rdx        # B_row += n*8
    addq $8, %rcx          # tmp_ptr++
    addq $8, %r9           # y_ptr++
    incq %r11              # i++
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
