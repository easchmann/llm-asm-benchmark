.code64
.text
.globl trmm
.type trmm, @function

trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    # Computes: B = alpha * A^T * B  (A is unit lower triangular, m x m)
    #
    # (A^T * B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # Process rows top-to-bottom so that rows k>i still hold original values.

    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Set up working registers
    mov  r12, rdi      # r12 = m
    mov  rbx, rsi      # rbx = n
    mov  r13, rdx      # r13 = A base
    mov  r14, rcx      # r14 = B base

    # Store alpha on stack (for repeated broadcast)
    sub  rsp, 16
    movq (%rsp), xmm0

    # Outer loop: for i = 0 to m-1
    xor  ebp, ebp

.outer:
    cmp  ebp, r12
    jge  .finish

    # rsi = &B[i][0]
    mov  rsi, rbx
    imul rsi, rbp
    lea  rsi, [r14 + rsi*8]

    # Number of 4-double (ymm) column groups
    mov  r15, rbx
    shr  r15, 2

    # --- Vectorized part: process 4 columns at a time ---
    xor  rcx, rcx      # rcx = column group index

.col4:
    cmp  rcx, r15
    jge  .tail

    # Load B[i][rcx*4 .. rcx*4+3] into ymm0 as accumulator
    movdqu ymm0, [rsi + rcx*32]

    # k loop: k = i+1 to m-1
    mov  r8, r12
    sub  r8, rbp
    dec  r8               # r8 = m - 1 - i (number of k iterations)
    jz   .scale

    # a_ptr = &A[i+1][i]  = A + ((i+1)*m + i) * 8
    lea  rax, [rbp + 1]
    imul rax, r12
    add  rax, rbp
    lea  rax, [r13 + rax*8]

    # b_ptr = &B[i+1][0]  = B + (i+1)*n*8
    lea  rdx, [rbp + 1]
    imul rdx, rbx
    lea  rdx, [r14 + rdx*8]

.kloop:
    vbroadcastsd ymm5, (rax)
    movdqu   ymm4, [rdx + rcx*32]
    vmulpd   ymm4, ymm4, ymm5
    vaddpd   ymm0, ymm0, ymm4

    lea  rax, [rax + r12*8]     # a_ptr += m*8  (next row of A, same col i)
    lea  rdx, [rdx + rbx*8]     # b_ptr += n*8  (next row of B)

    dec  r8
    jnz  .kloop

.scale:
    vbroadcastsd ymm6, (%rsp)
    vmulpd   ymm0, ymm0, ymm6
    movdqu   [rsi + rcx*32], ymm0

    inc  rcx
    jmp  .col4

    # --- Scalar tail: remaining n % 4 columns ---
.tail:
    mov  r8, r15
    shl  r8, 2               # r8 = first tail column

.tail_loop:
    cmp  r8, rbx
    jge  .next_row

    # Accumulate B[i][r8] + sum A[k][i]*B[k][r8]
    movsd xmm0, [rsi + r8*8]

    mov  r9, r12
    sub  r9, rbp
    dec  r9
    jz   .scale_tail

    lea  rax, [rbp + 1]
    imul rax, r12
    add  rax, rbp
    lea  rax, [r13 + rax*8]

    lea  rdx, [rbp + 1]
    imul rdx, rbx
    lea  rdx, [r14 + rdx*8]

.ktail:
    movsd  xmm5, (rax)
    movsd  xmm4, [rdx + r8*8]
    mulsd  xmm4, xmm5
    addsd  xmm0, xmm4

    lea  rax, [rax + r12*8]
    lea  rdx, [rdx + rbx*8]

    dec  r9
    jnz  .ktail

.scale_tail:
    movsd  xmm6, (%rsp)
    mulsd  xmm0, xmm6
    movsd  [rsi + r8*8], xmm0

    inc  r8
    jmp  .tail_loop

.next_row:
    inc  ebp
    jmp  .outer

.finish:
    add  rsp, 16
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    pop  rbp
    ret

.size trmm, .-trmm
