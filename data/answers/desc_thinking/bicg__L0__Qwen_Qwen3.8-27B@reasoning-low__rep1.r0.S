    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp            # 16-byte stack alignment

    # Load parameters (System V ABI)
    mov %rdi, %r12           # r12 = m
    mov %rsi, %r13           # r13 = n
    mov %rdx, %r14           # r14 = A
    mov %rcx, %r15           # r15 = s
    mov %r8,  %rbx           # rbx = q
    mov %r9,  %rdi           # rdi = p
    mov 16(%rbp), %rsi       # rsi = r (7th arg on stack)

    # --- Zero s[0..m-1] ---
    xor %eax, %eax
    mov %r12, %rcx
.Lzero:
    movq %rax, (%r15)
    addq $8, %r15
    decq %rcx
    jne .Lzero
    leaq (,%r12,8), %rax
    subq %rax, %r15          # restore r15 to point at s[0]

    # Precompute m & 3 and m & ~3
    mov %r12, %rax
    andq $3, %rax
    mov %rax, %r10           # r10 = m & 3
    mov %r12, %rax
    andq $-4, %rax
    mov %rax, %r8            # r8 = m & ~3

    # Outer loop: i = 0 .. n-1
    test %r13, %r13
    je .Ldone
    xor %r11, %r11           # r11 = i

.Louter:
    cmpq %r13, %r11
    jge .Ldone

    # Load r[i] and broadcast to all lanes
    movsd (%rsi,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0      # ymm0 = [r_i, r_i, r_i, r_i]

    # Initialize vector q-accumulator
    vpxor %ymm1, %ymm1, %ymm1

    # Compute start of row i: A + i*m (as byte offset)
    movq %r11, %rax
    imulq %r12, %rax
    leaq (,%rax,8), %rax
    leaq (%r14,%rax), %rax

    # Set up inner-loop pointers
    mov %rax, %rcx           # rcx = A + i*m (row pointer)
    mov %rdi, %rdx           # rdx = p
    mov %r15, %r9            # r9 = s

    # --- Vector inner loop: 4 doubles per iteration ---
    movq %r8, %rax
    shrq $2, %rax            # rax = (m & ~3) / 4
    test %rax, %rax
    je .Lscalar

.Lvec:
    vmovupd (%rcx), %ymm2    # ymm2 = A[j..j+3]
    vmovupd (%rdx), %ymm3    # ymm3 = p[j..j+3]
    vmovupd (%r9),  %ymm4    # ymm4 = s[j..j+3]

    # s[j..j+3] += r_i * A[j..j+3]
    vmulpd %ymm0, %ymm2, %ymm5   # ymm5 = r_i * A
    vaddpd %ymm5, %ymm4, %ymm4   # ymm4 = s + r_i*A
    vmovupd %ymm4, (%r9)         # store s

    # q_acc += A[j..j+3] * p[j..j+3]
    vmulpd %ymm2, %ymm3, %ymm5   # ymm5 = A * p
    vaddpd %ymm5, %ymm1, %ymm1   # ymm1 += A*p

    addq $32, %rcx
    addq $32, %rdx
    addq $32, %r9
    decq %rax
    jne .Lvec

    # --- Scalar remainder: 0 to 3 elements ---
.Lscalar:
    xorpd %xmm7, %xmm7       # scalar q-accumulator for remainder
    movq %r10, %rax
    test %rax, %rax
    je .Lreduce

.Lsc:
    movsd (%rcx), %xmm4      # xmm4 = A[j]
    movsd %xmm4, %xmm5       # save A[j]
    mulsd %xmm0, %xmm4       # xmm4 = r_i * A[j]
    movsd (%r9), %xmm6       # xmm6 = s[j]
    addsd %xmm4, %xmm6       # xmm6 = s[j] + r_i*A[j]
    movsd %xmm6, (%r9)       # store s[j]
    mulsd (%rdx), %xmm5      # xmm5 = A[j] * p[j]
    addsd %xmm5, %xmm7       # q_scalar += A[j]*p[j]

    addq $8, %rcx
    addq $8, %rdx
    addq $8, %r9
    decq %rax
    jne .Lsc

    # --- Reduce ymm1 to scalar and store q[i] ---
.Lreduce:
    vextractf128 $1, %ymm1, %xmm4   # xmm4 = high half [c, d]
    vaddpd %xmm4, %xmm1, %xmm1      # xmm1 = [a+c, b+d]
    vshufpd $1, %xmm1, %xmm1, %xmm4 # xmm4 = [b+d, a+c]
    vaddpd %xmm4, %xmm1, %xmm1      # xmm1 = [sum, sum]
    addsd %xmm7, %xmm1              # add scalar remainder
    movsd %xmm1, (%rbx,%r11,8)     # q[i] = sum

    incq %r11
    jmp .Louter

.Ldone:
    addq $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size bicg, .-bicg
