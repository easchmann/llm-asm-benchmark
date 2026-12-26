/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * For each row i of B (increasing):
 *     B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * Rows k > i are still unmodified when row i is processed, so the update
 * is done in place: row i accumulates A[k][i] * row_k for k = i+1..m-1,
 * then the row is scaled by alpha.
 *
 * Registers (System V): rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B.
 * Uses AVX (VEX-encoded) only; no FMA, no AVX-512, no calls.
 */

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push %rbx
    push %rbp
    push %r12
    push %r14
    push %r15

    mov  %rdi, %r8              # r8  = m
    mov  %rsi, %r9              # r9  = n
    mov  %rdx, %r10             # r10 = A
    mov  %rcx, %r11             # r11 = B
    lea  0(,%r9,8), %r12        # r12 = row stride of B in bytes (n*8)

    xor  %rbx, %rbx             # rbx = i = 0

.Louter:
    cmp  %r8, %rbx
    jge  .Ldone

    mov  %rbx, %rax
    imul %r12, %rax
    lea  (%r11, %rax), %rbp     # rbp = &B[i][0]

    lea  1(%rbx), %r14          # r14 = k = i+1

.Lk:
    cmp  %r8, %r14
    jge  .Lscale

    mov  %r14, %rax
    imul %r8, %rax
    add  %rbx, %rax             # rax = k*m + i
    vbroadcastsd (%r10, %rax, 8), %ymm1   # ymm1 = A[k][i] (broadcast)
                                          # xmm1 low lane = A[k][i]

    mov  %r14, %rax
    imul %r12, %rax
    lea  (%r11, %rax), %r15     # r15 = &B[k][0]

    xor  %rsi, %rsi             # rsi = j = 0
    mov  %r9, %rcx
    and  $-4, %rcx              # rcx = n rounded down to multiple of 4

.Lvec:
    cmp  %rcx, %rsi
    jge  .Lvec_done
    vmovupd (%r15, %rsi, 8), %ymm2      # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2         # * A[k][i]
    vmovupd (%rbp, %rsi, 8), %ymm3      # B[i][j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbp, %rsi, 8)
    add  $4, %rsi
    jmp  .Lvec

.Lvec_done:
.Ltail:
    cmp  %r9, %rsi
    jge  .Lk_next
    vmovsd (%r15, %rsi, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rbp, %rsi, 8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbp, %rsi, 8)
    inc  %rsi
    jmp  .Ltail

.Lk_next:
    inc  %r14
    jmp  .Lk

.Lscale:
    vbroadcastsd %xmm0, %ymm0           # ymm0 = alpha (broadcast)
    xor  %rsi, %rsi
    mov  %r9, %rcx
    and  $-4, %rcx

.Lsvec:
    cmp  %rcx, %rsi
    jge  .Lstail_s
    vmovupd (%rbp, %rsi, 8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rbp, %rsi, 8)
    add  $4, %rsi
    jmp  .Lsvec

.Lstail_s:
    cmp  %r9, %rsi
    jge  .Lrow_next
    vmovsd (%rbp, %rsi, 8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%rbp, %rsi, 8)
    inc  %rsi
    jmp  .Lstail_s

.Lrow_next:
    inc  %rbx
    jmp  .Louter

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
