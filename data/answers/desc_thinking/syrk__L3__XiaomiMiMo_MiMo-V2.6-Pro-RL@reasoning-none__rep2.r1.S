.text
.globl syrk
.type syrk, @function

syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r8              # r8 = n
    movq %rsi, %r9              # r9 = m
    movq %rdx, %r12             # r12 = C
    movq %rcx, %r13             # r13 = A

    xorpd %xmm15, %xmm15        # xmm15 = 0.0

    # Test beta == 0
    ucomisd %xmm15, %xmm1
    jp .Lbeta_nonzero
    je .L_beta_zero

.Lbeta_nonzero:
    # --- Initialize C = beta * C ---
    xorq %rax, %rax             # i = 0
.Linit_outer:
    cmpq %r8, %rax
    jge .L_init_done
    imulq %r8, %rax, %r10       # r10 = i*n
    leaq (%r12,%r10,8), %r15    # r15 = &C[i][0]
    imulq %r9, %rax, %r10       # r10 = i*m
    leaq (%r13,%r10,8), %r14    # r14 = &A[i][0]

    xorq %rcx, %rcx             # j = 0
.Linit_inner:
    cmpq %rax, %rcx
    jg .Linit_inner_done
    movsd (%r15,%rcx,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r15,%rcx,8)
    incq %rcx
    jmp .Linit_inner
.Linit_inner_done:
    incq %rax
    jmp .Linit_outer

.L_init_done:
    jmp .L_acc_outer

.L_beta_zero:
    # --- Zero out lower triangle of C ---
    xorq %rax, %rax
.Lzero_outer:
    cmpq %r8, %rax
    jge .L_zero_done
    imulq %r8, %rax, %r10
    leaq (%r12,%r10,8), %r15    # &C[i][0]
    xorq %rcx, %rcx
.Lzero_inner:
    cmpq %rax, %rcx
    jg .Lzero_inner_done
    movsd %xmm15, (%r15,%rcx,8)
    incq %rcx
    jmp .Lzero_inner
.Lzero_inner_done:
    incq %rax
    jmp .Lzero_outer

.L_zero_done:

.L_acc_outer:
    # for i = 0..n-1
    xorq %rax, %rax
.Lacc_loop_i:
    cmpq %r8, %rax
    jge .L_return

    imulq %r9, %rax, %r10
    leaq (%r13,%r10,8), %r14    # r14 = &A[i][0]
    imulq %r8, %rax, %r10
    leaq (%r12,%r10,8), %r15    # r15 = &C[i][0]

    xorq %rcx, %rcx
.Lacc_loop_j:
    cmpq %rax, %rcx
    jg .Lacc_j_done

    # r11 = &A[j][0]
    imulq %r9, %rcx, %r10
    leaq (%r13,%r10,8), %r11

    # Dot product over k = 0..m-1
    xorpd %xmm5, %xmm5          # sum0 (v0 accumulator)
    xorpd %xmm7, %xmm7          # sum0 upper half (builtin)
    xorpd %xmm3, %xmm3          # sum1 (v1 accumulator)
    xorpd %xmm6, %xmm6          # sum1 upper half (builtin)

    xorq %rdx, %rdx             # k = 0
    movq %r9, %rsi              # m

.Lacc_loop_k:
    cmpq %rsi, %rdx
    jge .Lacc_k_done

    movsd (%r14,%rdx,8), %xmm0
    mulsd (%r11,%rdx,8), %xmm0
    addsd %xmm0, %xmm5

    incq %rdx
    jmp .Lacc_loop_k

.Lacc_k_done:
    # sum = sum0 + sum1
    addsd %xmm6, %xmm5

    # multiply by alpha and add to C[i][j]
    movsd (%r15,%rcx,8), %xmm2
    mulsd %xmm0, %xmm5
    addsd %xmm5, %xmm2
    movsd %xmm2, (%r15,%rcx,8)

    incq %rcx
    jmp .Lacc_loop_j

.Lacc_j_done:
    incq %rax
    jmp .Lacc_loop_i

.L_return:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk
