/*
 * gesummv implementation using AVX2 instructions.
 * Computes y = alpha * A * x + beta * B * x
 *
 * Arguments (System V AMD64 ABI):
 *   RDI: n (long)
 *   XMM0: alpha (double)
 *   XMM1: beta (double)
 *   RSI: A (const double*)
 *   RDX: B (const double*)
 *   RCX: tmp (double*)
 *   R8: x (const double*)
 *   R9: y (double*)
 */
.text
.globl gesummv
.type gesummv, @function
gesummv:
    # --- Prologue & Argument Save ---
    # Save callee-saved registers we will use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments into callee-saved registers for the outer loop
    movq %rdi, %rbp     # rbp = n
    movq %rsi, %r12     # r12 = A
    movq %rdx, %r13     # r13 = B
    movq %rcx, %r14     # r14 = tmp
    movq %r8, %r15      # r15 = x
    # r9 = y (keep in r9)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = [beta, beta, beta, beta]

    # --- Phase 1: tmp = alpha * A * x ---
    # Loop over rows i = 0 to n-1
    xorl %eax, %eax             # eax = i (row index)

.outer_loop_A:
    cmpq %rbp, %rax
    jge .done_A

    # Initialize accumulator for dot product
    vxorpd %ymm2, %ymm2, %ymm2  # ymm2 = sum vector (4 doubles)

    # Pointers for current row
    movq %r12, %rdi             # rdi = A base
    leaq (%rdi,%rax,8), %rdi    # rdi = &A[i*0] (will scale by n later)
    # Better: rdi = A + i*n
    imulq %rbp, %rax            # rax = i * n
    leaq (%r12,%rax,8), %rdi    # rdi = &A[i*n]
    movq %r15, %rsi             # rsi = x

    # Inner loop over columns j, step 4
    xorl %ecx, %ecx             # ecx = j
.inner_loop_A:
    cmpq %rbp, %rcx
    jge .horizontal_add_A

    # Load 4 elements from A row
    vmovupd (%rdi,%rcx,8), %ymm3   # ymm3 = A[i, j:j+3]
    # Load 4 elements from x
    vmovupd (%rsi,%rcx,8), %ymm4   # ymm4 = x[j:j+3]

    # Multiply A * x
    vmulpd %ymm4, %ymm3, %ymm3     # ymm3 = A*x

    # Accumulate
    vaddpd %ymm3, %ymm2, %ymm2     # ymm2 += ymm3

    addq $4, %rcx
    jmp .inner_loop_A

.horizontal_add_A:
    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 128 bits
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] += xmm2[1]
    # xmm2[0] now contains the dot product

    # Multiply by alpha
    vmulsd %xmm0, %xmm2, %xmm2

    # Store to tmp[i]
    movsd %xmm2, (%r14,%rax,8)      # tmp[i] = alpha * dot(A[i,:], x)

    # Next row
    movq %rax, %rdx                 # save i*n
    movl %edx, %eax                 # eax = i (but we need i+1)
    # Actually easier: increment i counter separately
    # Let's restart loop with inc counter
    movq %rbp, %rax                 # dummy, we use a separate counter
    # Better: use a register for i
    # We used rax for i*n. Let's use rbx for i.
    # Reorganizing registers would be cleaner, but let's fix with current state:
    # rax holds i*n. Next i is (i+1). Next index = rax + n.
    addq %rbp, %rax                 # rax = (i+1)*n
    jmp .outer_loop_A

.done_A:
    # --- Phase 2: y = tmp + beta * B * x ---
    # Loop over rows i = 0 to n-1
    xorl %eax, %eax             # eax = i (row index), will compute i*n in loop

.outer_loop_B:
    cmpq %rbp, %rax
    jge .done_B

    # Load tmp[i] into accumulator
    movsd (%r14,%rax,8), %xmm2      # xmm2 = tmp[i]
    vcvtsd2pd %xmm2, %xmm2, %ymm2   # ymm2 = [tmp[i], 0, 0, 0] (only low 64-bit valid)

    # Pointers for current row of B
    imulq %rbp, %rax            # rax = i * n
    leaq (%r13,%rax,8), %rdi    # rdi = &B[i*n]
    movq %r15, %rsi             # rsi = x

    # Inner loop over columns j, step 4
    xorl %ecx, %ecx             # ecx = j
.inner_loop_B:
    cmpq %rbp, %rcx
    jge .horizontal_add_B

    # Load 4 elements from B row
    vmovupd (%rdi,%rcx,8), %ymm3   # ymm3 = B[i, j:j+3]
    # Load 4 elements from x
    vmovupd (%rsi,%rcx,8), %ymm4   # ymm4 = x[j:j+3]

    # Multiply B * x
    vmulpd %ymm4, %ymm3, %ymm3     # ymm3 = B*x

    # Scale by beta
    vmulpd %ymm1, %ymm3, %ymm3     # ymm3 = beta * B * x

    # Accumulate
    vaddpd %ymm3, %ymm2, %ymm2     # ymm2 += ymm3

    addq $4, %rcx
    jmp .inner_loop_B

.horizontal_add_B:
    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = high 128 bits
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] += xmm2[1]
    # xmm2[0] now contains tmp[i] + beta * dot(B[i,:], x)

    # Store to y[i]
    movsd %xmm2, (%r9,%rax,8)       # y[i] = result

    # Next row
    addq %rbp, %rax                 # rax = (i+1)*n
    jmp .outer_loop_B

.done_B:
    # --- Epilogue ---
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
