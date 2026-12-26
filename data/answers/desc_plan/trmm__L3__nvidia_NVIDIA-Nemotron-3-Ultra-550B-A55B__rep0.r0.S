.section .text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # Compute n_vec = n & ~3
    movq %r13, %r10
    andq $-4, %r10         # n_vec

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]

    # Initialize i = 0, i*n = 0
    xorq %rbx, %rbx        # i = 0
    xorq %r8, %r8          # i * n = 0

.Louter_loop:
    cmpq %r12, %rbx
    jge .Louter_done

    # Vector column loop: j from 0 to n_vec-1 step 4
    xorq %rbp, %rbp        # j = 0

.Lvector_loop:
    cmpq %r10, %rbp
    jge .Lscalar_loop

    # Load B[i][j..j+3] into ymm1
    leaq (%r15, %r8, 8), %rdi        # rdi = B + i*n*8
    leaq (%rdi, %rbp, 8), %rdi       # rdi += j*8
    vmovupd (%rdi), %ymm1            # load 4 doubles

    # Inner loop k from i+1 to m-1
    leaq 1(%rbx), %rsi      # k = i+1

.Linner_loop:
    cmpq %r12, %rsi
    jge .Linner_done

    # Load A[k][i] and broadcast to ymm2
    movq %rsi, %rax
    mulq %r12                # rax = k * m
    leaq (%r14, %rax, 8), %rdi      # rdi = A + k*m*8
    leaq (%rdi, %rbx, 8), %rdi      # rdi += i*8
    vmovsd (%rdi), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][j..j+3] into ymm3
    movq %rsi, %rax
    mulq %r13                # rax = k * n
    leaq (%r15, %rax, 8), %rdi      # rdi = B + k*n*8
    leaq (%rdi, %rbp, 8), %rdi      # rdi += j*8
    vmovupd (%rdi), %ymm3

    # Accumulate: ymm2 = ymm2 * ymm3; ymm1 = ymm1 + ymm2
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    incq %rsi
    jmp .Linner_loop

.Linner_done:
    # Scale by alpha
    vmulpd %ymm0, %ymm1, %ymm1

    # Store result to B[i][j..j+3]
    leaq (%r15, %r8, 8), %rdi
    leaq (%rdi, %rbp, 8), %rdi
    vmovupd %ymm1, (%rdi)

    addq $4, %rbp
    jmp .Lvector_loop

.Lscalar_loop:
    movq %r10, %rbp        # j = n_vec

.Lscalar_loop_start:
    cmpq %r13, %rbp
    jge .Lscalar_done

    # Load B[i][j] into xmm1
    leaq (%r15, %r8, 8), %rdi
    leaq (%rdi, %rbp, 8), %rdi
    vmovsd (%rdi), %xmm1

    # Inner loop k from i+1 to m-1
    leaq 1(%rbx), %rsi      # k = i+1

.Lscalar_inner_loop:
    cmpq %r12, %rsi
    jge .Lscalar_inner_done

    # Load A[k][i]
    movq %rsi, %rax
    mulq %r12
    leaq (%r14, %rax, 8), %rdi
    leaq (%rdi, %rbx, 8), %rdi
    vmovsd (%rdi), %xmm2

    # Load B[k][j]
    movq %rsi, %rax
    mulq %r13
    leaq (%r15, %rax, 8), %rdi
    leaq (%rdi, %rbp, 8), %rdi
    vmovsd (%rdi), %xmm3

    # Accumulate: xmm2 = xmm2 * xmm3; xmm1 = xmm1 + xmm2
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    incq %rsi
    jmp .Lscalar_inner_loop

.Lscalar_inner_done:
    # Scale by alpha (xmm0)
    vmulsd %xmm0, %xmm1, %xmm1

    # Store result
    leaq (%r15, %r8, 8), %rdi
    leaq (%rdi, %rbp, 8), %rdi
    vmovsd %xmm1, (%rdi)

    incq %rbp
    jmp .Lscalar_loop_start

.Lscalar_done:
    # Next i
    incq %rbx
    addq %r13, %r8         # r8 += n
    jmp .Louter_loop

.Louter_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmm, .-trmm
