# gemm: C = alpha * A * B + beta * C
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major
# x86-64 System V:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   r9  = C
#   [rsp+8]  = A
#   [rsp+16] = B

    .text
    .globl gemm
    .p2align 4

# Registers:
#   r10 = A (loaded from stack)
#   r11 = B (loaded from stack)
#   r12 = i
#   r13 = j
#   r14 = k
#   rbx = ptr_A_i (base of row i of A)
#   r15 = ptr_C_i (base of row i of C)
#   rax = temp
#   rcx = temp
#   xmm0 = alpha (preserve)
#   xmm1 = beta (preserve)
#   xmm2 = accumulator
#   xmm3, xmm4 = temp

gemm:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Save original stack pointer
    mov rbp, rsp

    # Load A and B from original stack
    # After 6 pushes, rsp points to saved r15
    # Original: [orig_rsp+0]=ret, [orig_rsp+8]=A, [orig_rsp+16]=B
    # After 6 pushes: orig_rsp = rsp + 6*8 = rsp + 48
    # So A is at [rsp+48], B is at [rsp+56]
    mov r10, [rsp+48]     # A
    mov r11, [rsp+56]     # B

    # rdi = ni, rsi = nj, rdx = nk
    # r9 = C
    # xmm0 = alpha, xmm1 = beta

    # Check for zero dimensions (problem says at least 1, but be safe)
    test rdi, rdi
    jle .done
    test rsi, rsi
    jle .done
    test rdx, rdx
    jle .done

    xor r12, r12          # i = 0

.Li_loop:
    cmp r12, rdi
    jge .done

    # Compute base pointer for row i of A and C
    # A row i: A + i * nk * 8
    # C row i: C + i * nj * 8
    mov rax, r12
    imul rax, rdx          # i * nk
    lea rbx, [r10 + rax*8]  # ptr_A_i = A + i*nk*8

    mov rax, r12
    imul rax, rsi          # i * nj
    lea r15, [r9 + rax*8]   # ptr_C_i = C + i*nj*8

    xor r13, r13          # j = 0

.Lj_loop:
    cmp r13, rsi
    jge .Lnext_i

    # Accumulator for sum
    xorpd xmm2, xmm2

    xor r14, r14          # k = 0

.Lk_loop:
    cmp r14, rdx
    jge .Lk_done

    # Load A[i,k]: ptr_A_i + k*8
    mov rax, r14
    lea rax, [rbx + rax*8]
    movsd xmm3, [rax]

    # Load B[k,j]: B + k*nj + j
    # B[k,j] = B[k*nj + j]
    mov rax, r14
    imul rax, rsi          # k * nj
    add rax, r13           # k*nj + j
    lea rax, [r11 + rax*8]
    movsd xmm4, [rax]

    mulsd xmm3, xmm4
    addsd xmm2, xmm3

    inc r14
    jmp .Lk_loop

.Lk_done:
    # xmm2 = sum
    # C[i,j] = alpha * sum + beta * C[i,j]
    # Load C[i,j]
    mov rax, r13
    lea rax, [r15 + rax*8]
    movsd xmm4, [rax]

    mulsd xmm2, xmm0       # alpha * sum
    mulsd xmm4, xmm1       # beta * C[i,j]
    addsd xmm2, xmm4       # alpha*sum + beta*C[i,j]

    movsd [rax], xmm2

    inc r13
    jmp .Lj_loop

.Lnext_i:
    inc r12
    jmp .Li_loop

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

    .size gemm, .-gemm
