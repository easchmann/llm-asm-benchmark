	.text
	.globl syrk
	.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments per System V AMD64 ABI:
# rdi = n
# rsi = m
# xmm0 = alpha
# xmm1 = beta
# rdx = C
# rcx = A
# r8  = (unused, next integer arg)

# We compute: for i in 0..n-1, for j in 0..i:
#   C[i][j] = alpha * dot(A[i], A[j]) + beta * C[i][j]
# where dot(A[i], A[j]) = sum_{k=0}^{m-1} A[i][k] * A[j][k]

# We'll use scalar SSE2/AVX to keep it simple but correct.

syrk:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    mov     rbp, rsp

    # Save parameters
    mov     rbx, rdi        # n
    mov     r12, rsi        # m
    movsd   xmm2, [rsp+16]  # alpha
    movsd   xmm3, [rsp+24]  # beta
    mov     r14, rdx        # C
    mov     r15, rcx        # A

    # Set up outer loop counter
    xor     rbp, rbp        # rbp = i

.syrk_outer:
    cmp     rbp, rbx
    jge     .syrk_done

    # i = rbp
    # For this i, compute row A[i] pointer
    # A[i] starts at A + i*m*8 bytes
    mov     r11, rbp
    imul    r11, r12
    shl     r11, 3
    lea     r13, [r15 + r11]    # r13 = &A[i][0]

    # Inner loop: j from 0 to i
    xor     r10, r10        # j

.syrk_inner:
    cmp     r10, rbp
    jg      .syrk_next_i

    # j = r10
    # Compute pointer to A[j]
    mov     rax, r10
    imul    rax, r12
    shl     rax, 3
    lea     r9, [r15 + rax]   # r9 = &A[j][0]

    # Compute dot product of A[i] and A[j]: sum_{k=0}^{m-1} A[i][k]*A[j][k]
    xorpd   xmm5, xmm5        # accumulator = 0
    xor     rax, rax          # k = 0

.syrk_dot:
    cmp     rax, r12
    jge     .syrk_dot_done

    movsd   xmm6, [r13 + rax*8]    # A[i][k]
    movsd   xmm7, [r9 + rax*8]     # A[j][k]
    mulsd   xmm6, xmm7
    addsd   xmm5, xmm6
    inc     rax
    jmp     .syrk_dot

.syrk_dot_done:
    # xmm5 = dot product
    # Now compute: C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] is at C + i*n*8 + j*8
    mov     rax, rbp
    imul    rax, rbx
    imul    rax, r10      # Wait, need i*n + j
    # Actually: index = i * n + j
    mov     rax, rbp
    imul    rax, rbx
    add     rax, r10
    shl     rax, 3
    lea     rax, [r14 + rax]    # rax = &C[i][j]

    # Load old C[i][j]
    movsd   xmm8, [rax]
    mulsd   xmm8, xmm3          # beta * C[i][j]
    mulsd   xmm5, xmm2          # alpha * dot
    addsd   xmm8, xmm5          # beta*C + alpha*dot
    movsd   [rax], xmm8

    inc     r10
    jmp     .syrk_inner

.syrk_next_i:
    inc     rbp
    jmp     .syrk_outer

.syrk_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

	.size syrk, .-syrk
