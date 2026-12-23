.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Copy arguments to callee-saved registers
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A
    mov %rdi, %r12        # n
    mov %rsi, %r13        # m
    mov %rdx, %r14        # C base
    mov %rcx, %r15        # A base
    # alpha stays in %xmm0, beta in %xmm1

    # Precompute stride_A = m * 8, m4 = m & -4
    mov %r13, %r8
    shl $3, %r8           # %r8 = stride_A (bytes per row of A)
    mov %r13, %r9
    and $-4, %r9          # %r9 = m4 (largest multiple of 4 <= m)

    # Outer loop: i = 0 .. n-1
    xor %rbx, %rbx        # i = 0
.outer_loop:
    cmp %r12, %rbx
    jge .outer_done

    # base_C_i = C + i * n * 8
    mov %rbx, %rax
    imul %r12, %rax
    shl $3, %rax
    add %r14, %rax
    mov %rax, %rsi        # %rsi = current_C (points to C[i][0])

    # base_A_i = A + i * m * 8
    mov %rbx, %rax
    imul %r13, %rax
    shl $3, %rax
    add %r15, %rax
    mov %rax, %r11        # %r11 = base_A_i (fixed for this i)

    mov %r15, %rdx        # %rdx = cur_A_j_base (starts at row 0 of A)

    mov %rbx, %r10
    inc %r10              # %r10 = inner loop count = i + 1

.inner_loop:
    # Dot product of row i (base_A_i in %r11) and row j (cur_A_j_base in %rdx)
    vxorpd %ymm4, %ymm4, %ymm4    # clear vector accumulator

    # ---- Vectorised part (4 doubles per iteration) ----
    mov %r11, %rax        # pointer for A[i]
    mov %rdx, %rcx        # pointer for A[j]
    mov %r9, %rdi
    shr $2, %rdi          # %rdi = m4 / 4 (number of 4-double chunks)
    test %rdi, %rdi
    jz .vector_done
.vector_loop:
    vmovupd (%rax), %ymm5
    vmovupd (%rcx), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    add $32, %rax
    add $32, %rcx
    dec %rdi
    jnz .vector_loop
.vector_done:

    # ---- Horizontal sum of YMM4 -> XMM4 (scalar dot product) ----
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4   # %xmm4[63:0] = sum of all 4 elements

    # ---- Scalar remainder (m - m4 elements) ----
    mov %r13, %rdi
    sub %r9, %rdi         # %rdi = remainder count
    test %rdi, %rdi
    jz .scalar_done
.scalar_loop:
    vmovsd (%rax), %xmm5
    vmovsd (%rcx), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    add $8, %rax
    add $8, %rcx
    dec %rdi
    jnz .scalar_loop
.scalar_done:

    # ---- Update C[i][j] = beta*C[i][j] + alpha*dot ----
    vmovsd (%rsi), %xmm5          # load C[i][j]
    vmulsd %xmm1, %xmm5, %xmm5    # beta * C[i][j]
    vmulsd %xmm0, %xmm4, %xmm4    # alpha * dot
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rsi)          # store back

    # ---- Advance pointers for next j ----
    add $8, %rsi                  # current_C += 8
    add %r8, %rdx                 # cur_A_j_base += stride_A

    dec %r10
    jnz .inner_loop

    inc %rbx
    jmp .outer_loop

.outer_done:
    vzeroupper                    # avoid AVX-SSE transition penalties
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
