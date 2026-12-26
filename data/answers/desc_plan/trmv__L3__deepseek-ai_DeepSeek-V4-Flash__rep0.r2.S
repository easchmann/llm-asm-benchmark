.globl trmv
.text

trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = L, rdx = x, rcx = y
    movq %rdi, %rbx               # rbx = n
    movq %rsi, %r14               # r14 = L
    movq %rdx, %r15               # r15 = x
    # rcx remains y

    movq %rbx, %r13               # r13 = n
    shlq $3, %r13                 # r13 = n * 8 (row stride in bytes)

    xorq %r12, %r12               # r12 = i = 0

.Louter_loop:
    cmpq %rbx, %r12               # if i >= n, done
    jge .Ldone

    # Compute L_row_base = r14 + i * r13
    movq %r14, %r10               # r10 = L base
    movq %r12, %rax               # rax = i
    imulq %r13, %rax              # rax = i * stride
    addq %rax, %r10               # r10 = L_row_base

    # Initialize accumulator ymm0 = 0.0
    vxorpd %ymm0, %ymm0, %ymm0

    xorq %r9, %r9                 # r9 = j = 0

    # Vectorized inner loop: while (j+3 <= i)
    # Check if we can do vector at all
    leaq 3(%r9), %rax             # rax = j+3
    cmpq %r12, %rax               # if (i < 3) skip vector loop
    jg .Lscalar_loop

.Lvec_loop:
    # Load 4 L elements: (r10 + j*8)
    movq %r9, %rax                # rax = j
    shlq $3, %rax                 # rax = j*8
    movq %r10, %r11
    addq %rax, %r11               # addr_L = r10 + j*8
    vmovupd (%r11), %ymm1

    # Load 4 x elements: (r15 + j*8)
    movq %r15, %r11
    addq %rax, %r11               # addr_x = r15 + j*8
    vmovupd (%r11), %ymm2

    # ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq $4, %r9                  # j += 4
    
    # Check if we can do another vector iteration
    leaq 3(%r9), %rax             # rax = j+3
    cmpq %r12, %rax               # if (j+3 > i) exit vector loop
    jle .Lvec_loop               # continue if j+3 <= i

.Lscalar_loop:
    cmpq %r12, %r9                # if j > i, exit scalar loop
    jg .Lstore

    # Load scalar L element
    movq %r9, %rax                # rax = j
    shlq $3, %rax                 # rax = j*8
    movq %r10, %r11
    addq %rax, %r11               # addr_L = r10 + j*8
    vmovsd (%r11), %xmm1

    # Load scalar x element
    movq %r15, %r11
    addq %rax, %r11               # addr_x = r15 + j*8
    vmovsd (%r11), %xmm2

    # Scalar multiply and add
    vmulsd %xmm2, %xmm1, %xmm1    # xmm1 = L * x
    vaddsd %xmm1, %xmm0, %xmm0    # xmm0 += L * x

    incq %r9
    jmp .Lscalar_loop

.Lstore:
    # Store result y[i] = lower double of xmm0
    movq %r12, %rax               # rax = i
    shlq $3, %rax                 # rax = i*8
    addq %rcx, %rax               # addr_y = y + i*8
    vmovsd %xmm0, (%rax)

    incq %r12                     # i++
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
