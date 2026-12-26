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
    movq %rdi, %rbx               # rbX = n
    movq %rsi, %r14               # r14 = L
    movq %rdx, %r15               # r15 = x
    # rcx remains y

    imulq $8, %rbx, %r13          # r13 = n * 8 (row stride)

    xorq %r12, %r12               # r12 = i = 0

.Louter_loop:
    cmpq %rbx, %r12               # if i >= n, done
    jge .Ldone

    # Compute L_row_base = r14 + i * r13
    movq %r14, %r10               # r10 = L base
    imulq %r13, %r12, %r11        # r11 = i * stride (but careful: we need r12 for later)
    # Since imulq writes to r11, keep r12 unchanged
    addq %r11, %r10               # r10 = L_row_base

    # Initialize accumulator ymm0 = 0.0
    vxorpd %ymm0, %ymm0, %ymm0

    xorq %r9, %r9                 # r9 = j = 0

    # Vectorized inner loop: while (j+3 <= i)
.Lvec_loop:
    leaq 3(%r9), %rax             # rax = j+3
    cmpq %r12, %rax               # if (j+3 > i) exit
    jg .Lscalar_loop

    # Load 4 L elements: (r10 + j*8)
    movq %r10, %r11
    imulq $8, %r9, %rax           # j * 8
    addq %rax, %r11               # addr_L = r10 + j*8
    vmovupd (%r11), %ymm1

    # Load 4 x elements: (r15 + j*8)
    movq %r15, %r11
    addq %rax, %r11               # addr_x = r15 + j*8
    vmovupd (%r11), %ymm2

    # ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    addq $4, %r9                  # j += 4
    jmp .Lvec_loop

.Lscalar_loop:
    cmpq %r12, %r9                # if j > i, exit
    jg .Lstore

    # Load scalar L element
    movq %r10, %r11
    imulq $8, %r9, %rax
    addq %rax, %r11
    vmovsd (%r11), %xmm1

    # Load scalar x element
    movq %r15, %r11
    addq %rax, %r11
    vmovsd (%r11), %xmm2

    # ymm0 += xmm1 * xmm2  (scalar)
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r9
    jmp .Lscalar_loop

.Lstore:
    # Store result y[i] = lower double of xmm0
    movq %rcx, %r11
    imulq $8, %r12, %rax          # i * 8
    addq %rax, %r11
    vmovsd %xmm0, (%r11)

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
