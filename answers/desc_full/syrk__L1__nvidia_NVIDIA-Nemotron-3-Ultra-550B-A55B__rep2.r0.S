.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp                # space for alpha and beta

    # Save alpha (xmm0) and beta (xmm1) on stack
    vmovsd %xmm0, (%rsp)         # alpha
    vmovsd %xmm1, 8(%rsp)        # beta

    # Copy arguments to callee-saved registers
    mov %rdi, %r12               # n
    mov %rsi, %r13               # m
    mov %rdx, %r14               # C
    mov %rcx, %r15               # A

    # Precompute m*8 and n*8 for row strides
    mov %r13, %r10
    shl $3, %r10                 # r10 = m * 8
    mov %r12, %r11
    shl $3, %r11                 # r11 = n * 8

    # Outer loop over i (0 .. n-1)
    xor %rbx, %rbx               # i = 0
outer_loop:
    cmp %r12, %rbx
    jge outer_end

    # Address of row i of A: A_i = A + i * m*8
    mov %rbx, %rax
    imul %r10, %rax
    add %r15, %rax               # rax = A_i

    # Address of row i of C: C_i = C + i * n*8
    mov %rbx, %rdx
    imul %r11, %rdx
    add %r14, %rdx               # rdx = C_i

    # Inner loop over j (0 .. i)
    xor %rbp, %rbp               # j = 0
inner_loop:
    cmp %rbx, %rbp
    jg inner_end

    # Address of row j of A: A_j = A + j * m*8
    mov %rbp, %rcx
    imul %r10, %rcx
    add %r15, %rcx               # rcx = A_j

    # Address of C[i][j]: C_i + j*8
    lea (%rdx, %rbp, 8), %rsi    # rsi = &C[i][j]

    # ---- Dot product of rows rax (A_i) and rcx (A_j), length m (r13) ----
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator = 0
    xor %r8, %r8                 # k = 0 (element index)

    # Vectorized part: process 4 doubles per iteration
    mov %r13, %r9
    shr $2, %r9                  # r9 = m / 4
    test %r9, %r9
    jz vector_done

vector_loop:
    vmovupd (%rax, %r8, 8), %ymm1   # load 4 doubles from A_i
    vmovupd (%rcx, %r8, 8), %ymm2   # load 4 doubles from A_j
    vmulpd %ymm2, %ymm1, %ymm1      # ymm1 = ymm1 * ymm2
    vaddpd %ymm1, %ymm0, %ymm0      # accumulator += ymm1
    add $4, %r8
    dec %r9
    jnz vector_loop

vector_done:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 4 lanes

    # Scalar remainder (m % 4 elements)
    mov %r13, %r9
    sub %r8, %r9                    # remainder count
    test %r9, %r9
    jz remainder_done

scalar_loop:
    vmovsd (%rax, %r8, 8), %xmm1
    vmovsd (%rcx, %r8, 8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r8
    dec %r9
    jnz scalar_loop

remainder_done:
    # Load alpha and beta from stack
    vmovsd (%rsp), %xmm1            # alpha
    vmovsd 8(%rsp), %xmm2           # beta

    # Load current C[i][j]
    vmovsd (%rsi), %xmm3

    # C[i][j] = beta * C[i][j] + alpha * dot
    vmulsd %xmm2, %xmm3, %xmm3      # xmm3 = beta * C
    vmulsd %xmm1, %xmm0, %xmm0      # xmm0 = alpha * dot
    vaddsd %xmm0, %xmm3, %xmm3      # xmm3 = result

    # Store back
    vmovsd %xmm3, (%rsi)

    # Next j
    inc %rbp
    jmp inner_loop

inner_end:
    # Next i
    inc %rbx
    jmp outer_loop

outer_end:
    # Epilogue
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size syrk, .-syrk
