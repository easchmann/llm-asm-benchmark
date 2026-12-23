# syrk: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Updates only the lower triangle (including diagonal) of C (n x n, row-major):
#   C[i*n+j] = alpha * dot(A[i*m .. i*m+m-1], A[j*m .. j*m+m-1]) + beta * C[i*n+j]
# for all j <= i. Upper triangle is left unchanged.
#
# SysV AMD64 calling convention:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save alpha/beta into registers that won't be used as scratch later
    vmovapd %xmm0, %xmm8        # xmm8 = alpha
    vmovapd %xmm1, %xmm9        # xmm9 = beta

    # Save callee-saved registers we will use
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12               # r12 = n
    mov %rsi, %r13               # r13 = m
    mov %rdx, %r15               # r15 = C base
    mov %rcx, %r14               # r14 = A base

    xor %r8, %r8                  # r8 = i = 0

.Louter:
    cmp %r12, %r8
    jge .Lend

    # rowA_i = A + i*m*8
    mov %r8, %rax
    imul %r13, %rax
    lea (%r14,%rax,8), %r11       # r11 = pointer to A row i

    xor %r9, %r9                  # r9 = j = 0

.Linner:
    cmp %r8, %r9
    jg .Linner_done                # exit when j > i

    # rowA_j = A + j*m*8
    mov %r9, %rax
    imul %r13, %rax
    lea (%r14,%rax,8), %rdi        # rdi = pointer to A row j

    # C address = C + (i*n + j)*8
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    lea (%r15,%rax,8), %rcx        # rcx = address of C[i][j]

    # ---- dot product of A row i and A row j, length m ----
    vxorpd %ymm0, %ymm0, %ymm0     # accumulator = 0
    xor %r10, %r10                 # k = 0
    mov %r13, %rsi                 # rsi = m
    and $-4, %rsi                  # rsi = largest multiple of 4 <= m

.Lvec_loop:
    cmp %rsi, %r10
    jge .Lvec_done
    vmovupd (%r11,%r10,8), %ymm1
    vmovupd (%rdi,%r10,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %r10
    jmp .Lvec_loop

.Lvec_done:
    vextractf128 $0x1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = sum of 4 lanes

.Lscalar_loop:
    cmp %r13, %r10
    jge .Lscalar_done
    vmovsd (%r11,%r10,8), %xmm1
    vmovsd (%rdi,%r10,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %r10
    jmp .Lscalar_loop

.Lscalar_done:
    # xmm0 = dot product
    vmulsd %xmm8, %xmm0, %xmm0     # xmm0 = alpha * dot
    vmovsd (%rcx), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1     # xmm1 = beta * C[i][j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)

    inc %r9
    jmp .Linner

.Linner_done:
    inc %r8
    jmp .Louter

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

    .size syrk, .-syrk
