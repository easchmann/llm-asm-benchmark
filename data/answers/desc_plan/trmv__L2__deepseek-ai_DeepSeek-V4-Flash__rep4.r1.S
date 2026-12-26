.globl trmv
.text

trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r13          # r13 = L base pointer
    movq %rdx, %r14          # r14 = x base pointer
    movq %rcx, %r15          # r15 = y base pointer

    # Outer loop initialization
    xorl %ebp, %ebp          # i = 0

.Louter_loop:
    cmpq %rbx, %rbp
    jge .Ldone

    # Compute row start pointer: L + i * n * 8
    movq %rbp, %rax          # rax = i
    imulq %rbx, %rax         # rax = i * n
    shlq $3, %rax            # rax = i * n * 8
    addq %r13, %rax          # rax = L + offset
    movq %rax, %rdi          # rdi = row pointer (L row start)

    # x pointer to start: x + 0
    movq %r14, %rdx          # rdx = x pointer

    # Zero vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner vector loop
    # Check if i >= 3 (so at least 4 elements in row)
    movq %rbp, %rax          # rax = i
    subq $3, %rax            # rax = i - 3
    jl .Lno_vector           # if i < 3, skip vector loop

    # j = 0, loop while j <= i-3
    xorl %ecx, %ecx          # j = 0

.Lvector_loop:
    cmpq %rax, %rcx
    jg .Lvector_done

    vmovupd (%rdi), %ymm1    # load 4 L[i][j..j+3]
    vmovupd (%rdx), %ymm2    # load 4 x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rdi           # advance L pointer by 4 doubles
    addq $32, %rdx           # advance x pointer by 4 doubles
    addq $4, %rcx            # j += 4
    jmp .Lvector_loop

.Lvector_done:
    # Horizontal reduction: sum all 4 values in ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0   # xmm0 = low[0]+high[0], low[1]+high[1]
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = total sum
    # Now xmm0[0] contains full sum of vector part
    vmovapd %xmm0, %xmm1        # move to scalar accumulator
    jmp .Lscalar_loop

.Lno_vector:
    # No vector part, scalar accumulator = 0, start j = 0
    vxorpd %xmm1, %xmm1, %xmm1
    xorl %ecx, %ecx           # j = 0

.Lscalar_loop:
    # Handle remaining scalar elements from j to i (inclusive)
    cmpq %rbp, %rcx
    jg .Lstore_result

    vmovsd (%rdi), %xmm2     # L[i][j]
    vmovsd (%rdx), %xmm3     # x[j]
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    addq $8, %rdi
    addq $8, %rdx
    incq %rcx
    jmp .Lscalar_loop

.Lstore_result:
    # Store y[i] = xmm1[0]
    movq %rbp, %rax
    shlq $3, %rax            # i * 8
    addq %r15, %rax          # + y base
    vmovsd %xmm1, (%rax)

    incq %rbp                # i++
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
