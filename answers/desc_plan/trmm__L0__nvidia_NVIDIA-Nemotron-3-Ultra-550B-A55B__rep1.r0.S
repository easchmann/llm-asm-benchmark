.text
.globl trmm
.type trmm, @function
trmm:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # ------------------------------------------------------------
    # Argument copy (System V AMD64 ABI)
    #   RDI = m, RSI = n, XMM0 = alpha, RDX = A, RCX = B
    # ------------------------------------------------------------
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # ------------------------------------------------------------
    # Precompute strides and constants
    # ------------------------------------------------------------
    movq %r12, %rbp
    salq $3, %rbp          # m8 = m * 8  (byte stride of A rows)
    movq %r13, %r10
    salq $3, %r10          # n8 = n * 8  (byte stride of B rows)

    vbroadcastsd %xmm0, %ymm0   # YMM0 = [alpha, alpha, alpha, alpha]

    # Vector loop limit: process 4 columns (32 bytes) while j_off <= n8-32
    movq %r10, %rsi
    subq $32, %rsi         # rsi = n8 - 32 (used only when n8 >= 32)

    # ------------------------------------------------------------
    # Loop invariants that advance with the outer index i
    # ------------------------------------------------------------
    movq %r15, %r8         # B_i_base = B + i * n8
    movq %r14, %r9         # A_col_i_base = A + i * 8
    xorq %rdi, %rdi        # im8 = i * m8
    xorq %rbx, %rbx        # i = 0

.Louter_loop:
    # ------------------------------------------------------------
    # Vectorized column loop (4 doubles per iteration)
    # ------------------------------------------------------------
    xorq %rdx, %rdx        # j_off = 0
    cmpq $32, %r10
    jl .Lscalar_col_loop   # if n < 4, skip vector loop entirely

.Lvec_col_loop:
    # Load B[i, j:j+4] (original values) into YMM1
    vmovupd (%r8, %rdx), %ymm1

    # Inner reduction loop: k = i+1 .. m-1
    movq %r12, %rcx
    subq %rbx, %rcx
    decq %rcx              # rcx = m - i - 1
    jle .Lvec_k_done       # no iterations?

    # A_ptr = A_col_i_base + im8 + m8 = R9 + RDI + RBP
    leaq (%r9, %rdi), %rax
    addq %rbp, %rax
    # B_k_ptr = B_i_base + n8 + j_off = R8 + R10 + RDX
    leaq (%r8, %r10), %r11
    addq %rdx, %r11

.Lk_loop_vec:
    vbroadcastsd (%rax), %ymm2        # broadcast A[k*m + i]
    vmovupd (%r11), %ymm3             # load B[k, j:j+4]
    vmulpd %ymm2, %ymm3, %ymm4        # ymm4 = A_ki * B_kj
    vaddpd %ymm4, %ymm1, %ymm1        # accumulate
    addq %rbp, %rax                   # next A element in column
    addq %r10, %r11                   # next B row
    decq %rcx
    jne .Lk_loop_vec

.Lvec_k_done:
    vmulpd %ymm0, %ymm1, %ymm1        # scale by alpha
    vmovupd %ymm1, (%r8, %rdx)        # store B[i, j:j+4]

    addq $32, %rdx                    # j_off += 32
    cmpq %rsi, %rdx
    jbe .Lvec_col_loop

    # ------------------------------------------------------------
    # Scalar remainder loop (1–3 columns)
    # ------------------------------------------------------------
.Lscalar_col_loop:
    cmpq %r10, %rdx
    jge .Louter_next

.Lscalar_col_loop_body:
    movsd (%r8, %rdx), %xmm1          # load B[i, j]

    movq %r12, %rcx
    subq %rbx, %rcx
    decq %rcx                         # rcx = m - i - 1
    jle .Lscalar_k_done

    leaq (%r9, %rdi), %rax
    addq %rbp, %rax
    leaq (%r8, %r10), %r11
    addq %rdx, %r11

.Lk_loop_scalar:
    movsd (%rax), %xmm2               # A[k*m + i]
    movsd (%r11), %xmm3               # B[k, j]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    addq %rbp, %rax
    addq %r10, %r11
    decq %rcx
    jne .Lk_loop_scalar

.Lscalar_k_done:
    mulsd %xmm0, %xmm1                # scale by alpha
    movsd %xmm1, (%r8, %rdx)          # store B[i, j]

    addq $8, %rdx
    cmpq %r10, %rdx
    jl .Lscalar_col_loop_body

    # ------------------------------------------------------------
    # Advance outer loop index i
    # ------------------------------------------------------------
.Louter_next:
    incq %rbx
    addq %r10, %r8         # B_i_base += n8
    addq $8, %r9           # A_col_i_base += 8
    addq %rbp, %rdi        # im8 += m8
    cmpq %r12, %rbx
    jl .Louter_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret

.size trmm, .-trmm
