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

    # Save arguments to callee-saved registers
    mov r14, rdi      # r14 = ni
    mov r15, rsi      # r15 = nj
    mov r12, rdx      # r12 = nk
    mov r13, r8       # r13 = C pointer
    mov rbx, r9       # rbx = A pointer
    mov r10, [rbp+40] # r10 = B pointer (rbp+8 is saved r15, rbp+16 is saved r14, rbp+24 is saved r13, rbp+32 is saved r12, rbp+40 is B)

    # Save alpha and beta to XMM registers we'll use throughout
    # alpha in xmm0, beta in xmm1
    movapd xmm14, xmm0   # xmm14 = alpha
    movapd xmm15, xmm1   # xmm15 = beta

    # Loop over i from 0 to ni-1
    mov rcx, rax       # i = 0 (rax is 0)

.Lloop_i:
    cmp rcx, r14
    jge .Ldone_i

    # For each i, loop over j from 0 to nj-1
    xor rdx, rdx       # j = 0

.Lloop_j:
    cmp rdx, r15
    jge .Lnext_i

    # Initialize dot product accumulator
    xorpd xmm2, xmm2   # dot = 0.0

    # For each k from 0 to nk-1
    xor rax, rax       # k = 0

.Lloop_k:
    cmp rax, r12
    jge .Lafter_k

    # Load A[i][k]: A + i*nk + k
    # A[i][k] at rbx + rcx*r12 + rax
    lea r11, [rbx + rcx*r12 + rax*8]
    movsd xmm3, [r11]

    # Load B[k][j]: B + k*nj + j
    # B[k][j] at r10 + rax*r15 + rdx
    lea r11, [r10 + rax*r15 + rdx*8]
    mulsd xmm3, [r11]

    # Accumulate
    addsd xmm2, xmm3

    inc rax
    jmp .Lloop_k

.Lafter_k:
    # dot = xmm2
    # C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] at C + i*nj + j = r13 + rcx*r15 + rdx

    # Compute alpha * dot
    mulsd xmm2, xmm14   # xmm2 = alpha * dot

    # Load C[i][j]
    lea r11, [r13 + rcx*r15 + rdx*8]
    movsd xmm3, [r11]

    # beta * C[i][j]
    mulsd xmm3, xmm15   # xmm3 = beta * C[i][j]

    # Sum
    addsd xmm2, xmm3   # xmm2 = alpha*dot + beta*C[i][j]

    # Store back to C[i][j]
    movsd [r11], xmm2

    inc rdx
    jmp .Lloop_j

.Lnext_i:
    inc rcx
    jmp .Lloop_i

.Ldone_i:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size gemm, .-gemm
