.text
.globl gemm
.type gemm, @function

# System V x86-64 calling convention:
# rdi = ni (long)
# rsi = nj (long)
# rdx = nk (long)
# xmm0 = alpha (double)
# xmm1 = beta (double)
# r8  = C (double*)
# r9  = A (const double*)
# [rsp+8] = B (const double*)

gemm:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r10
    push r11

    # Save arguments to callee-saved registers
    mov r14, rdi      # r14 = ni
    mov r15, rsi      # r15 = nj
    mov r12, rdx      # r12 = nk
    mov r13, r8       # r13 = C pointer
    mov rbx, r9       # rbx = A pointer
    mov r10, [rbp+64] # r10 = B pointer (8 args before + 7 pushed regs)

    # Save alpha and beta to XMM registers
    # Note: we need to be careful with xmm register usage
    # Let's use different xmm registers for alpha and beta
    # We'll use xmm0 and xmm1 as they contain alpha and beta initially
    # But we need to preserve them. Let's use xmm6 for alpha and xmm7 for beta
    movsd xmm6, xmm0   # xmm6 = alpha
    movsd xmm7, xmm1   # xmm7 = beta

    # Loop over i from 0 to ni-1
    xor rax, rax     # i = 0

.Lloop_i:
    cmp rax, r14
    jge .Ldone_i

    # For each i, loop over j from 0 to nj-1
    xor rcx, rcx       # j = 0

.Lloop_j:
    cmp rcx, r15
    jge .Lnext_i

    # Initialize dot product accumulator
    xorpd xmm2, xmm2   # dot = 0.0

    # For each k from 0 to nk-1
    xor rdx, rdx       # k = 0

.Lloop_k:
    cmp rdx, r12
    jge .Lafter_k

    # Load A[i][k]: A + i*nk + k
    # A[i][k] at rbx + i*nk + k, byte offset = (i*nk + k) * 8
    imul r11, rax, r12  # r11 = i * nk
    add r11, rdx        # r11 = i*nk + k
    sal r11, 3          # byte offset
    add r11, rbx        # r11 = address of A[i][k]
    movsd xmm3, [r11]   # xmm3 = A[i][k]

    # Load B[k][j]: B + k*nj + j
    # B[k][j] at r10 + k*nj + j, byte offset = (k*nj + j) * 8
    imul r11, rdx, r15  # r11 = k * nj
    add r11, rcx        # r11 = k*nj + j
    sal r11, 3          # byte offset
    add r11, r10        # r11 = address of B[k][j]
    mulsd xmm3, [r11]   # xmm3 = A[i][k] * B[k][j]

    # Accumulate
    addsd xmm2, xmm3

    inc rdx
    jmp .Lloop_k

.Lafter_k:
    # dot = xmm2
    # C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] at C + i*nj + j, byte offset = (i*nj + j) * 8

    # Compute alpha * dot
    mulsd xmm2, xmm6   # xmm2 = alpha * dot

    # Load C[i][j]
    imul r11, rax, r15  # r11 = i * nj
    add r11, rcx        # r11 = i*nj + j
    sal r11, 3          # byte offset
    add r11, r13        # r11 = address of C[i][j]
    movsd xmm3, [r11]   # xmm3 = C[i][j]

    # beta * C[i][j]
    mulsd xmm3, xmm7   # xmm3 = beta * C[i][j]

    # Sum
    addsd xmm2, xmm3   # xmm2 = alpha*dot + beta*C[i][j]

    # Store back to C[i][j]
    movsd [r11], xmm2

    inc rcx
    jmp .Lloop_j

.Lnext_i:
    inc rax
    jmp .Lloop_i

.Ldone_i:
    pop r11
    pop r10
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size gemm, .-gemm
