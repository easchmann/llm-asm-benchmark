.text
.globl trmm
.type trmm, @function
trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    # rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq %rdi, %rbx          # m
    movq %rsi, %rbp          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B

    # Broadcast alpha to ymm0 (AVX)
    vbroadcastsd %xmm0, %ymm0

    # Precompute m*8 and n*8
    movq %rbx, %r10
    shlq $3, %r10            # r10 = m*8
    movq %rbp, %r11
    shlq $3, %r11            # r11 = n*8

    # n_vec = n & ~3 (number of columns processable by 256-bit vectors)
    movq %rbp, %r8
    andq $-4, %r8            # r8 = n_vec

    # Initialize running pointers for the i-loop
    movq %r13, %r9           # B_i_base = B (i=0)
    leaq (%r12,%r10), %rdi   # A_k_start = A + m*8 (i=0)

    xorq %r14, %r14          # i = 0

.loop_i:
    cmpq %rbx, %r14
    jge .end_i

    # Vectorized loop over j_base (step 4)
    xorq %r15, %r15          # j_base = 0
.loop_j_vec:
    cmpq %r8, %r15
    jge .loop_j_scalar

    # Compute address of B[i*n + j_base] into rsi
    leaq (%r9,%r15,8), %rsi

    # Load accumulator from B[i*n + j_base]
    vmovupd (%rsi), %ymm1

    # Initialize k = i+1
    movq %r14, %rax
    incq %rax                # k = i+1
    cmpq %rbx, %rax
    jge .done_k_loop_vec

    # Initialize pointers for k-loop
    movq %rdi, %rdx                      # A_val_ptr = A_k_start
    leaq (%rsi,%r11), %rcx               # B_k_ptr = B_i_j_ptr + n*8

.k_loop_vec:
    vmovsd (%rdx), %xmm2
    vbroadcastsd %xmm2, %ymm2            # broadcast A[k*m+i]
    vmovupd (%rcx), %ymm3                # load B[k*n + j_base .. j_base+3]
    vmulpd %ymm2, %ymm3, %ymm2           # ymm2 = A * B
    vaddpd %ymm2, %ymm1, %ymm1           # acc += ymm2
    addq %r10, %rdx
    addq %r11, %rcx
    incq %rax
    cmpq %rbx, %rax
    jl .k_loop_vec

.done_k_loop_vec:
    vmulpd %ymm0, %ymm1, %ymm1           # multiply by alpha
    vmovupd %ymm1, (%rsi)                # store result

    addq $4, %r15
    jmp .loop_j_vec

.loop_j_scalar:
    cmpq %rbp, %r15
    jge .end_j_loop

.scalar_loop:
    # Compute address of B[i*n + j_base] into rsi
    leaq (%r9,%r15,8), %rsi

    # Load scalar accumulator
    movsd (%rsi), %xmm1

    # Initialize k = i+1
    movq %r14, %rax
    incq %rax
    cmpq %rbx, %rax
    jge .done_k_loop_scalar

    # Initialize pointers
    movq %rdi, %rdx
    leaq (%rsi,%r11), %rcx

.k_loop_scalar:
    movsd (%rdx), %xmm2
    mulsd (%rcx), %xmm2
    addsd %xmm2, %xmm1
    addq %r10, %rdx
    addq %r11, %rcx
    incq %rax
    cmpq %rbx, %rax
    jl .k_loop_scalar

.done_k_loop_scalar:
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)

    incq %r15
    cmpq %rbp, %r15
    jl .scalar_loop

.end_j_loop:
    # Update running pointers for next i
    incq %r14
    addq %r11, %r9             # B_i_base += n*8
    addq %r10, %rdi            # A_k_start += m*8
    addq $8, %rdi              # A_k_start += 8  (total m*8+8)
    jmp .loop_i

.end_i:
    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
