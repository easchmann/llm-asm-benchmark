# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# Per row i (0-based):
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   y[i]   = sum_j B[i*n+j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * y[i]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) for the main reduction and scalar SSE/AVX for the tail.
# No AVX-512, no external calls.

    .text
    .globl  gesummv
    .p2align 4
gesummv:
    /* Callee-saved registers used: rbx, rbp, r12-r15 */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Argument mapping:
         rdi = n, xmm0 = alpha, xmm1 = beta
         rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y            */
    mov     %rdi, %rbx          # rbx = n
    mov     %rsi, %r12          # r12 = A (current row pointer)
    mov     %rdx, %r13          # r13 = B (current row pointer)
    mov     %r8,  %r14          # r14 = x
    mov     %r9,  %r15          # r15 = y (current element pointer)

    mov     %rbx, %rsi
    shl     $3, %rsi            # rsi = row stride in bytes = n * 8
    mov     %rbx, %rbp          # rbp = number of rows remaining

    .p2align 4
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     # accA (dot product of A row)
    vxorpd  %ymm3, %ymm3, %ymm3     # accB (dot product of B row)
    xor     %eax, %eax              # j = 0

.Lvec_loop:
    /* remaining = n - j */
    mov     %rbx, %rdx
    sub     %rax, %rdx
    cmp     $4, %rdx
    jl      .Ltail

    /* 4-wide vector accumulation */
    vmovupd (%r12,%rax,8), %ymm4        # A[i][j..j+3]
    vmovupd (%r14,%rax,8), %ymm5        # x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd (%r13,%rax,8), %ymm4        # B[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $4, %rax
    jmp     .Lvec_loop

.Ltail:
    cmp     %rbx, %rax
    jge     .Lrow_done

    /* scalar tail */
    vmovsd  (%r12,%rax,8), %xmm4        # A[i][j]
    vmovsd  (%r14,%rax,8), %xmm5        # x[j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  (%r13,%rax,8), %xmm4        # B[i][j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    inc     %rax
    jmp     .Ltail

.Lrow_done:
    /* horizontal reduction: sum of 4 lanes (upper 128 bits unused) */
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # xmm2 low lane = sum_j A[i][j]*x[j]
    vhaddpd %xmm3, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3         # xmm3 low lane = sum_j B[i][j]*x[j]

    /* y[i] = alpha * tmp[i] + beta * dotB */
    vmulsd  %xmm0, %xmm2, %xmm4         # xmm4 = alpha * dotA
    vmulsd  %xmm1, %xmm3, %xmm5         # xmm5 = beta  * dotB
    vaddsd  %xmm5, %xmm4, %xmm4         # xmm4 = y[i]

    vmovsd  %xmm2, (%rcx)               # tmp[i] = dotA
    vmovsd  %xmm4, (%r15)               # y[i]

    add     $8, %rcx                    # advance tmp
    add     $8, %r15                    # advance y
    add     %rsi, %r12                  # next row of A
    add     %rsi, %r13                  # next row of B

    dec     %rbp
    jnz     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .note.GNU-stack,"",@progbits
