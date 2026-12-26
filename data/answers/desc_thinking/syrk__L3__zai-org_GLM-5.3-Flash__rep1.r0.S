    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes C = beta*C + alpha*A*A^T for the lower triangle (j <= i) of the
# n x n row-major matrix C, where A is n x m row-major.  Entries of C above
# the diagonal are left untouched.
#
# System V register usage on entry:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Internal registers:
#   rbx  = m*8  (byte stride between rows of A)
#   r12  = A base, r13 = C base
#   r8   = i (row index of C / A), r9 = &C[i][0]
#   r10  = &A[i][0], r11 = &A[j][0]
#   rax  = j, rcx = k, rdx = scratch
#   xmm14 = beta, xmm15 = alpha
#   ymm2 = vector dot accumulator, xmm3 = scalar tail accumulator
#
syrk:
    push    %rbx
    push    %r12
    push    %r13

    mov     %rsi, %rbx
    shl     $3, %rbx                  # rbx = m * 8 (bytes per A row)
    mov     %rcx, %r12                # r12 = A
    mov     %rdx, %r13                # r13 = C
    vmovsd  %xmm0, %xmm15, %xmm15     # xmm15 = alpha
    vmovsd  %xmm1, %xmm14, %xmm14     # xmm14 = beta

    xor     %r8d, %r8d                # i = 0
.Li_loop:
    # r9 = &C[i][0]  = C + i*n*8
    mov     %r8, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    lea     (%r13, %rax), %r9

    # r10 = &A[i][0] = A + i*m*8
    mov     %r8, %rax
    imul    %rbx, %rax
    lea     (%r12, %rax), %r10

    mov     %r12, %r11                # r11 = &A[j][0] = A (j = 0)
    xor     %eax, %eax                # j = 0

.Lj_loop:
    # dot = sum_{k} A[i][k] * A[j][k]
    vxorpd  %ymm2, %ymm2, %ymm2       # vector accumulator
    xor     %ecx, %ecx                # k = 0

.Lvec_loop:
    lea     4(%rcx), %rdx             # k + 4
    cmp     %rsi, %rdx
    jg      .Ltail                    # fewer than 4 elements left
    vmovupd (%r10, %rcx, 8), %ymm0    # A[i][k..k+3]
    vmovupd (%r11, %rcx, 8), %ymm1    # A[j][k..k+3]
    vmulpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    mov     %rdx, %rcx                # k += 4
    jmp     .Lvec_loop

.Ltail:
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar accumulator for the tail
.Ltail_loop:
    cmp     %rsi, %rcx
    jge     .Ldot_done
    vmovsd  (%r10, %rcx, 8), %xmm0
    vmovsd  (%r11, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    inc     %rcx
    jmp     .Ltail_loop

.Ldot_done:
    # horizontal sum of ymm2 into xmm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm2, %xmm2       # full dot product
    vmulsd  %xmm15, %xmm2, %xmm2      # alpha * dot

    # C[i][j] = beta * C[i][j] + alpha * dot   (only for j <= i)
    vmulsd  (%r9, %rax, 8), %xmm14, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9, %rax, 8)

    inc     %rax                      # j++
    add     %rbx, %r11                # Arow_j += m
    cmp     %r8, %rax                 # j <= i ?
    jle     .Lj_loop

    inc     %r8                       # i++
    cmp     %rdi, %r8
    jl      .Li_loop

    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   syrk, .-syrk
