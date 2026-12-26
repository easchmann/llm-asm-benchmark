    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Save callee-saved registers
    movq 8(%rsp), %r10          # r pointer (first stack argument)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store parameters in callee-saved registers
    movq %rdi, %rbx             # m
    movq %rsi, %rbp             # n
    movq %rdx, %r12             # A
    movq %rcx, %r13             # s
    movq %r8, %r14              # q
    movq %r9, %r15              # p

    # Zero s vector
    xorl %eax, %eax             # j = 0
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_s_loop:
    cmpq %rbx, %rax
    jge .Lzero_s_done
    leaq -4(%rbx), %rcx         # m - 4
    cmpq %rcx, %rax
    jg .Lzero_s_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lzero_s_loop
.Lzero_s_scalar:
    movq $0, (%r13,%rax,8)
    incq %rax
    jmp .Lzero_s_loop
.Lzero_s_done:

    # Outer loop over rows (i = 0 .. n-1)
    xorl %esi, %esi             # i = 0
.Lrow_loop:
    cmpq %rbp, %rsi
    jge .Ldone

    # Compute row pointer: A + i*m
    movq %rsi, %rax
    imulq %rbx, %rax            # i*m
    leaq (%r12,%rax,8), %rdx    # row_ptr

    # Initialize accumulators for q[i]
    vxorpd %ymm4, %ymm4, %ymm4  # vector part
    vxorpd %xmm5, %xmm5, %xmm5  # scalar remainder part

    # Inner loop over columns (j = 0 .. m-1)
    xorl %ecx, %ecx             # j = 0
.Linner_vec:
    cmpq %rbx, %rcx
    jge .Linner_done
    # Check for full 4-element chunk
    leaq -4(%rbx), %rax
    cmpq %rax, %rcx
    jg .Linner_scalar

    # --- 4 columns at once ---
    vmovupd (%rdx,%rcx,8), %ymm1   # A[i*m + j .. j+3]
    vmovupd (%r15,%rcx,8), %ymm2   # p[j .. j+3]
    vmulpd %ymm2, %ymm1, %ymm3     # A * p
    vaddpd %ymm3, %ymm4, %ymm4     # accumulate q

    # Update s[j..j+3] += r[i] * A[i*m + j..j+3]
    vbroadcastsd (%r10,%rsi,8), %ymm0   # r[i] broadcast
    vmulpd %ymm0, %ymm1, %ymm5
    vmovupd (%r13,%rcx,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rcx,8)

    addq $4, %rcx
    jmp .Linner_vec

.Linner_scalar:
    # Handle remaining columns (1 to 3) one at a time
.Lscalar_loop:
    cmpq %rbx, %rcx
    jge .Linner_done

    vmovsd (%rdx,%rcx,8), %xmm1   # A[i*m + j]
    vmovsd (%r15,%rcx,8), %xmm2   # p[j]
    vmulsd %xmm2, %xmm1, %xmm3    # A * p
    vaddsd %xmm3, %xmm5, %xmm5    # accumulate q scalar

    # Update s[j] += r[i] * A[i*m + j]
    vmovsd (%r10,%rsi,8), %xmm0   # r[i]
    vmulsd %xmm0, %xmm1, %xmm7    # r[i] * A
    vmovsd (%r13,%rcx,8), %xmm6
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd %xmm6, (%r13,%rcx,8)

    incq %rcx
    jmp .Lscalar_loop

.Linner_done:
    # Combine vector and scalar parts of q[i]
    vextractf128 $1, %ymm4, %xmm6   # xmm6 = high 128 bits of ymm4
    vaddpd %xmm4, %xmm6, %xmm4      # xmm4 = (a0+a2, a1+a3)
    vpermilpd $0x2, %xmm4, %xmm6    # swap two doubles in xmm4
    vaddpd %xmm6, %xmm4, %xmm4      # xmm4 = (sum, sum)
    vaddsd %xmm5, %xmm4, %xmm4      # add scalar remainder
    vmovsd %xmm4, (%r14,%rsi,8)     # store q[i]

    incq %rsi
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
