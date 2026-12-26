.globl gesummv
.type gesummv, @function

.text
gesummv:
    # Save alpha and beta for later use (in xmm8, xmm9)
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Load x and y from the stack (since they are the 7th and 8th arguments)
    mov 8(%rsp), %rdx          # rdx = x
    mov 16(%rsp), %r11         # r11 = y

    # Preserve callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up constants
    mov %rdi, %r13             # r13 = n (loop bound)
    mov %rdi, %rsi
    shl $3, %rsi               # rsi = n * 8  (byte step per matrix row)
    xor %r12d, %r12d           # i = 0

.Lloop_rows:
    cmp %r13, %r12
    jge .Ldone

    # Compute row pointers for A and B
    mov %r12, %rax
    imul %rsi, %rax            # rax = i * step
    lea (%rcx, %rax), %r14     # r14 = A + i*step
    lea (%r8, %rax), %r15      # r15 = B + i*step

    # Reset x pointer for this row
    mov %rdx, %r10             # r10 = x (base)

    # Zero accumulators (YMM0 for A*x, YMM1 for B*x)
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    # j = 0
    xor %ebx, %ebx

    # Check if enough elements remain for the vector loop (>= 4)
    mov %r13, %rax
    sub %rbx, %rax
    cmp $4, %rax
    jl .Lscalar_tail

.Lvector_loop:
    # Load 4 doubles from A, B, and x
    vmovupd (%r14), %ymm2      # A[j..j+3]
    vmovupd (%r15), %ymm3      # B[j..j+3]
    vmovupd (%r10), %ymm4      # x[j..j+3]

    # accA += A * x
    vmulpd %ymm4, %ymm2, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    # accB += B * x
    vmulpd %ymm4, %ymm3, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    # Advance pointers and j
    add $32, %r14
    add $32, %r15
    add $32, %r10
    add $4, %rbx

    # Check if still >= 4 elements left
    mov %r13, %rax
    sub %rbx, %rax
    cmp $4, %rax
    jge .Lvector_loop

.Lscalar_tail:
    cmp %r13, %rbx
    jge .Lcompute_y

.Lscalar_loop:
    # Load scalar values
    vmovsd (%r14), %xmm2       # A[j]
    vmovsd (%r15), %xmm3       # B[j]
    vmovsd (%r10), %xmm4       # x[j]

    # accA += A[j] * x[j]
    vmulsd %xmm4, %xmm2, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    # accB += B[j] * x[j]
    vmulsd %xmm4, %xmm3, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

    add $8, %r14
    add $8, %r15
    add $8, %r10
    inc %rbx
    cmp %r13, %rbx
    jl .Lscalar_loop

.Lcompute_y:
    # Reduce accA and accB to scalar sums (horizontal addition)
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0   # sumA in low scalar of ymm0
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1   # sumB in low scalar of ymm1

    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm8, %xmm0, %xmm0
    vmulsd %xmm9, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Store result to y[i]
    mov %r11, %rax
    mov %r12, %rcx
    imul $8, %rcx, %rcx
    add %rax, %rcx
    vmovsd %xmm0, (%rcx)

    # Next row
    inc %r12
    jmp .Lloop_rows

.Ldone:
    vzeroupper                   # Clean up AVX state
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
